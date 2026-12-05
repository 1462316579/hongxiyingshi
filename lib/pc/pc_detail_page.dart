import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/legacy.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/models/content_models.dart';
import '../mobile/core/models/video.dart';
import '../mobile/core/session.dart';
import '../mobile/reference/page/models/mediakit_video_controller.dart';
import '../mobile/widgets/player_danmaku.dart';
import 'pc_theme.dart';
import 'pc_widgets.dart';
import 'pc_window_controls.dart';

/// PC 视频详情页。
///
/// 对齐桌面流媒体截图结构：
/// - 左侧大区：视频播放区（media_kit + 弹幕层）
/// - 右侧小区：视频简介、元信息、详情/讨论 Tab、选集网格
/// - 底部横条：全局播放控制 + 弹幕输入 + 音量/全屏
class PcDetailPage extends StatefulWidget {
  const PcDetailPage({
    super.key,
    required this.vodId,
    this.drama = false,
    this.autoPlay = false,
  });

  final int vodId;
  final bool drama;
  final bool autoPlay;

  @override
  State<PcDetailPage> createState() => _PcDetailPageState();
}

enum _PcDetailTab { details, discussion }

class _PcDetailPageState extends State<PcDetailPage> {
  final MobileApi _api = MobileApi.instance;

  late final MediaKitVideoController _playerController;
  final List<StreamSubscription<dynamic>> _subs = [];
  VoidCallback? _playerListener;

  final GlobalKey<PlayerDanmakuState> _danmakuKey =
      GlobalKey<PlayerDanmakuState>();
  final FocusNode _videoFocus = FocusNode(debugLabel: 'PcDetailPage.video');
  final TextEditingController _danmakuController = TextEditingController();
  final TextEditingController _commentController = TextEditingController();

  bool _loading = true;
  String? _error;
  VideoDetail? _detail;

  int _sourceIndex = 0;
  int _episodeIndex = 0;

  bool _resolving = false;
  bool _playerError = false;
  String? _playerErrorMessage;

  bool _playing = false;
  bool _buffering = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _volume = 80;
  bool _isFullscreen = false;
  bool _danmakuEnabled = true;

  _PcDetailTab _tab = _PcDetailTab.details;

  bool _favorite = false;
  int? _favoriteId;
  bool _favoriteBusy = false;

  bool _commentsLoading = false;
  bool _commentSending = false;
  List<CommentItem> _comments = const [];

  int get _mid => widget.drama ? 13 : 1;

  List<PlaySource> get _sources => _detail?.playSources ?? const [];

  PlaySource? get _currentSource {
    if (_sources.isEmpty) return null;
    return _sources[_sourceIndex.clamp(0, _sources.length - 1)];
  }

  List<PlayEpisode> get _episodes => _currentSource?.episodes ?? const [];

  PlayEpisode? get _currentEpisode {
    if (_episodes.isEmpty) return null;
    return _episodes[_episodeIndex.clamp(0, _episodes.length - 1)];
  }

  bool get _canNext => _episodeIndex < _episodes.length - 1;
  bool get _canPrev => _episodeIndex > 0;

  @override
  void initState() {
    super.initState();
    _playerController = MediaKitVideoController(
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: false,
      ),
    );
    _playerListener = () {
      if (!mounted) return;
      final v = _playerController.value;
      setState(() {
        _playing = v.isPlaying;
        _position = v.position;
        _duration = v.duration;
        _volume = v.volume;
        _buffering = v.isBuffering;
        if (v.hasError && !v.isInitialized) {
          _playerError = true;
          _playerErrorMessage = v.errorDescription;
        }
      });
    };
    _playerController.addListener(_playerListener!);
    _subs.add(
      _playerController.completedStream.listen((completed) {
        if (completed && _canNext) _nextEpisode();
      }),
    );
    _playerController.setVolume(_volume);
    _load();
  }

  @override
  void dispose() {
    if (_isFullscreen) {
      windowManager.setFullScreen(false).catchError((_) {});
    }
    for (final s in _subs) {
      s.cancel();
    }
    if (_playerListener != null) {
      _playerController.removeListener(_playerListener!);
    }
    _playerController.dispose();
    _videoFocus.dispose();
    _danmakuController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  bool _started = false;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = widget.drama
          ? await _api.fetchDramaVideoDetail(widget.vodId)
          : await _api.fetchDetail(widget.vodId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _sourceIndex = 0;
        _episodeIndex = 0;
        _loading = false;
      });
      _loadFavorite();
      _loadComments();
      if (widget.autoPlay) {
        _started = true;
        _openCurrent();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openCurrent() async {
    final source = _currentSource;
    final episode = _currentEpisode;
    setState(() {
      _resolving = true;
      _playerError = false;
      _playerErrorMessage = null;
      _position = Duration.zero;
      _duration = Duration.zero;
    });

    if (source == null || episode == null) {
      setState(() {
        _resolving = false;
        _playerError = true;
        _playerErrorMessage = '没有可用的播放地址';
      });
      return;
    }

    try {
      final raw = episode.url;
      final lower = raw.toLowerCase();
      final needsParse = source.needsParse ||
          lower.contains('player-code-') ||
          lower.startsWith('section:') ||
          lower.startsWith('cycani_section:');
      final url = await _api.resolvePlayUrl(
        raw,
        customParseUrl: source.parseUrl,
        needsParse: needsParse,
        from: source.code,
      );
      if (!mounted) return;
      if (url == null || url.trim().isEmpty) {
        throw Exception('解析失败，没有可用的播放地址');
      }
      final headers = <String, String>{
        if (source.referer.isNotEmpty) 'Referer': source.referer,
      };
      await _playerController.open(
        url,
        headers: headers.isEmpty ? null : headers,
        play: _started || widget.autoPlay,
      );
      await _playerController.setVolume(_volume);
      _reportHistory();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _playerError = true;
        _playerErrorMessage = error.toString();
      });
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  Future<void> _reportHistory() async {
    try {
      await _api.addHistory(
        vodId: widget.vodId,
        mid: _mid,
        episodeIndex: _episodeIndex,
        progress: _position.inSeconds,
        duration: _duration.inSeconds,
        playSource: _currentSource?.code ?? '',
      );
    } catch (_) {}
  }

  void _setSource(int index) {
    if (index == _sourceIndex || index < 0 || index >= _sources.length) return;
    setState(() {
      _sourceIndex = index;
      _episodeIndex = 0;
      _started = true;
    });
    _openCurrent();
    _danmakuKey.currentState?.clear();
  }

  void _setEpisode(int index) {
    if (index == _episodeIndex || index < 0 || index >= _episodes.length) {
      return;
    }
    setState(() {
      _episodeIndex = index;
      _started = true;
    });
    _openCurrent();
    _danmakuKey.currentState?.clear();
  }

  void _nextEpisode() {
    if (_canNext) _setEpisode(_episodeIndex + 1);
  }

  void _prevEpisode() {
    if (_canPrev) _setEpisode(_episodeIndex - 1);
  }

  Future<void> _togglePlay() async {
    if (!_started) {
      setState(() => _started = true);
      await _openCurrent();
      return;
    }
    if (!_playerController.value.isInitialized && !_resolving) {
      await _openCurrent();
      return;
    }
    await _playerController.playOrPause();
  }

  Future<void> _seekBy(Duration delta) async {
    final target = _position + delta;
    final maxMs = _duration.inMilliseconds;
    final clamped = target.inMilliseconds.clamp(
      0,
      maxMs <= 0 ? 1 << 62 : maxMs,
    );
    await _playerController.seekTo(Duration(milliseconds: clamped));
  }

  Future<void> _seekTo(double ms) async {
    await _playerController.seekTo(Duration(milliseconds: ms.round()));
  }

  Future<void> _setVolume(double v) async {
    final clamped = v.clamp(0, 100).toDouble();
    setState(() => _volume = clamped);
    await _playerController.setVolume(clamped);
  }

  void _onVideoTap() {
    _videoFocus.requestFocus();
    _togglePlay();
  }

  void _onScrollVolume(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    // 滚轮向上 = 音量加大；向下 = 音量减小。
    _setVolume(_volume + (dy < 0 ? 5 : -5));
  }

  KeyEventResult _onVideoKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    // 只有视频区域获得焦点时才拦截按键，不影响输入框。
    if (!_videoFocus.hasFocus) return KeyEventResult.ignored;

    if (key == LogicalKeyboardKey.arrowLeft) {
      _seekBy(const Duration(seconds: -10));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _seekBy(const Duration(seconds: 10));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _setVolume(_volume + 5);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _setVolume(_volume - 5);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.mediaPlayPause) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      _togglePlay();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _toggleFullscreen() async {
    try {
      final next = !_isFullscreen;
      await windowManager.setFullScreen(next);
      if (mounted) setState(() => _isFullscreen = next);
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    if (!Session.instance.isLoggedIn) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先登录后收藏')));
      return;
    }
    if (_favoriteBusy) return;
    setState(() => _favoriteBusy = true);
    try {
      final result = await _api.toggleFavorite(
        vodId: widget.vodId,
        favorite: !_favorite,
        mid: _mid,
        favoriteId: _favoriteId,
      );
      if (!mounted) return;
      setState(() {
        _favorite = !_favorite;
        _favoriteId = result ?? _favoriteId;
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('收藏失败：$error')));
    } finally {
      if (mounted) setState(() => _favoriteBusy = false);
    }
  }

  Future<void> _loadFavorite() async {
    if (!Session.instance.isLoggedIn) return;
    try {
      final fav = await _api.isFavorite(widget.vodId, mid: _mid);
      if (!mounted) return;
      setState(() => _favorite = fav);
    } catch (_) {}
  }

  Future<void> _loadComments() async {
    setState(() => _commentsLoading = true);
    try {
      final paged = await _api.fetchComments(
        widget.vodId,
        page: 1,
        limit: 20,
        mid: _mid,
      );
      if (!mounted) return;
      setState(() => _comments = paged.items);
    } catch (_) {
      if (!mounted) return;
      setState(() => _comments = const []);
    } finally {
      if (mounted) setState(() => _commentsLoading = false);
    }
  }

  Future<void> _sendComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty || _commentSending) return;
    if (!Session.instance.isLoggedIn) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先登录后发表讨论')));
      return;
    }
    setState(() => _commentSending = true);
    try {
      await _api.addComment(widget.vodId, text, mid: _mid);
      _commentController.clear();
      await _loadComments();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('发送失败：$error')));
    } finally {
      if (mounted) setState(() => _commentSending = false);
    }
  }

  Future<void> _sendDanmaku() async {
    final text = _danmakuController.text.trim();
    if (text.isEmpty) return;
    _danmakuController.clear();
    await _danmakuKey.currentState?.sendLocal(text);
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (h > 0) return '$h:$m:$s';
    return '$m:$s';
  }

  Widget _buildPlayerSection() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: Colors.black,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Focus(
                focusNode: _videoFocus,
                autofocus: true,
                onKeyEvent: _onVideoKey,
                child: Listener(
                  onPointerSignal: _onScrollVolume,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _onVideoTap,
                    child: _VideoPane(
                      controller: _playerController.videoController,
                      vodId: widget.vodId,
                      episodeIndex: _episodeIndex,
                      position: _position,
                      isPlaying: _playing,
                      danmakuEnabled: _danmakuEnabled,
                      danmakuKey: _danmakuKey,
                      resolving: _resolving,
                      buffering: _buffering,
                      playerError: _playerError,
                      playerErrorMessage: _playerErrorMessage,
                      onRetry: _openCurrent,
                      started: _started,
                      poster: _api.imageUrl(_detail?.item.pic),
                      onStart: () {
                        if (_started) {
                          _togglePlay();
                        } else {
                          setState(() => _started = true);
                          _openCurrent();
                        }
                      },
                    ),
                  ),
                ),
              ),
            ),
            _BottomBar(
              playing: _playing,
              canPrev: _canPrev,
              canNext: _canNext,
              position: _position,
              duration: _duration,
              volume: _volume,
              danmakuController: _danmakuController,
              danmakuEnabled: _danmakuEnabled,
              onToggleDanmaku: () =>
                  setState(() => _danmakuEnabled = !_danmakuEnabled),
              onTogglePlay: _togglePlay,
              onPrev: _prevEpisode,
              onNext: _nextEpisode,
              onSeekBy: _seekBy,
              onSeekTo: _seekTo,
              onVolumeChanged: _setVolume,
              onSendDanmaku: _sendDanmaku,
              onToggleFullscreen: _toggleFullscreen,
              isFullscreen: _isFullscreen,
              fmt: _fmt,
            ),
          ],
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
    if (_error != null || _detail == null) {
      return Scaffold(
        backgroundColor: PcColors.bg,
        body: PcStatusView(
          message: _error ?? '加载失败',
          icon: Icons.cloud_off_rounded,
          onRetry: _load,
        ),
      );
    }

    final detail = _detail!;
    final item = detail.item;
    final source = _currentSource;
    final episode = _currentEpisode;
    final updateLabel = _updateLabel(detail);
    final episodeLabel = episode?.name.isNotEmpty ?? false
        ? episode!.name
        : '第${_episodeIndex + 1}集';

    return Scaffold(
      backgroundColor: PcColors.bg,
      body: Column(
        children: [
          _DetailTopBar(
            title: item.name.isNotEmpty ? item.name : '视频详情',
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 980;
                final player = _buildPlayerSection();
                final infoPanel = _InfoPanel(
                  detail: detail,
                  item: item,
                  currentSource: source,
                  currentEpisodeLabel: episodeLabel,
                  playing: _playing,
                  updateLabel: updateLabel,
                  sourceCount: _sources.length,
                  sources: _sources,
                  sourceIndex: _sourceIndex,
                  onSelectSource: _setSource,
                  tab: _tab,
                  onTabChanged: (tab) => setState(() => _tab = tab),
                  episodes: _episodes,
                  episodeIndex: _episodeIndex,
                  onSelectEpisode: _setEpisode,
                  favorite: _favorite,
                  favoriteBusy: _favoriteBusy,
                  onFavorite: _toggleFavorite,
                  comments: _comments,
                  commentsLoading: _commentsLoading,
                  commentController: _commentController,
                  commentSending: _commentSending,
                  onSendComment: _sendComment,
                );

                if (!wide) {
                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        player,
                        SizedBox(height: 520, child: infoPanel),
                      ],
                    ),
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              player,
                              const SizedBox(height: 16),
                              _DetailMetaBlock(
                                item: item,
                                detail: detail,
                                updateLabel: updateLabel,
                                episodeLabel: episodeLabel,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    infoPanel,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _updateLabel(VideoDetail detail) {
    final total = _episodes.length;
    final serial = detail.serial;
    if (detail.isEnd) {
      return total > 0 ? '已完结 $total 集' : '已完结';
    }
    final shown = serial > 0 ? serial : total;
    return shown > 0 ? '更新至 $shown 集' : '暂无选集';
  }
}

class _VideoPane extends StatelessWidget {
  const _VideoPane({
    required this.controller,
    required this.vodId,
    required this.episodeIndex,
    required this.position,
    required this.isPlaying,
    required this.danmakuEnabled,
    required this.danmakuKey,
    required this.resolving,
    required this.buffering,
    required this.playerError,
    required this.playerErrorMessage,
    required this.onRetry,
    required this.started,
    required this.poster,
    required this.onStart,
  });

  final VideoController controller;
  final int vodId;
  final int episodeIndex;
  final Duration position;
  final bool isPlaying;
  final bool danmakuEnabled;
  final GlobalKey<PlayerDanmakuState> danmakuKey;
  final bool resolving;
  final bool buffering;
  final bool playerError;
  final String? playerErrorMessage;
  final VoidCallback onRetry;
  final bool started;
  final String poster;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (started)
              Video(
                controller: controller,
                controls: NoVideoControls,
                fill: Colors.black,
                fit: BoxFit.contain,
              )
            else if (poster.isNotEmpty)
              Image.network(
                poster,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              )
            else
              const SizedBox.shrink(),
            if (started)
              PlayerDanmaku(
                key: danmakuKey,
                vodId: vodId,
                episodeIndex: episodeIndex,
                position: position,
                isPlaying: isPlaying,
                enabled: danmakuEnabled,
                opacity: 0.92,
                fontSize: 18,
              ),
            if (started && (buffering || resolving))
              const Center(child: CircularProgressIndicator()),
            if (started && playerError)
              _PlayerError(
                message: playerErrorMessage ?? '播放失败',
                onRetry: onRetry,
              ),
            if (!started)
              Center(
                child: Material(
                  color: Colors.black45,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onStart,
                    child: const Padding(
                      padding: EdgeInsets.all(18),
                      child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 44),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlayerError extends StatelessWidget {
  const _PlayerError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black87,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: PcColors.danger,
              size: 42,
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailTopBar extends StatelessWidget {
  const _DetailTopBar({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: PcColors.sidebar,
        border: Border(bottom: BorderSide(color: PcColors.line)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: '返回',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded, color: PcColors.text),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: PcColors.text,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          const PcWindowControls(),
        ],
      ),
    );
  }
}

class _DetailMetaBlock extends StatelessWidget {
  const _DetailMetaBlock({
    required this.item,
    required this.detail,
    required this.updateLabel,
    required this.episodeLabel,
  });

  final VideoItem item;
  final VideoDetail detail;
  final String updateLabel;
  final String episodeLabel;

  @override
  Widget build(BuildContext context) {
    final tags = <String>[
      if (item.year.trim().isNotEmpty) item.year.trim(),
      if (item.area.trim().isNotEmpty) item.area.trim(),
      if (item.lang.trim().isNotEmpty) item.lang.trim(),
      if (item.remarks.trim().isNotEmpty) item.remarks.trim(),
    ];
    final director = detail.director.trim();
    final actor = detail.actor.trim();
    final blurb = detail.blurb.trim();
    final content = detail.content.trim().isNotEmpty
        ? detail.content.trim()
        : blurb;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.name.isNotEmpty ? item.name : '未命名影片',
          style: const TextStyle(
            color: PcColors.text,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '$updateLabel · $episodeLabel',
          style: const TextStyle(color: PcColors.textFaint, fontSize: 13),
        ),
        if (tags.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in tags)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: PcColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: PcColors.line),
                  ),
                  child: Text(
                    t,
                    style: const TextStyle(
                      color: PcColors.textSoft,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (director.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            '导演：$director',
            style: const TextStyle(color: PcColors.textSoft, fontSize: 13),
          ),
        ],
        if (actor.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            '主演：$actor',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: PcColors.textSoft, fontSize: 13),
          ),
        ],
        if (content.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            content,
            style: const TextStyle(
              color: PcColors.textSoft,
              fontSize: 13,
              height: 1.6,
            ),
          ),
        ],
      ],
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({
    required this.detail,
    required this.item,
    required this.currentSource,
    required this.currentEpisodeLabel,
    required this.playing,
    required this.updateLabel,
    required this.sourceCount,
    required this.sources,
    required this.sourceIndex,
    required this.onSelectSource,
    required this.tab,
    required this.onTabChanged,
    required this.episodes,
    required this.episodeIndex,
    required this.onSelectEpisode,
    required this.favorite,
    required this.favoriteBusy,
    required this.onFavorite,
    required this.comments,
    required this.commentsLoading,
    required this.commentController,
    required this.commentSending,
    required this.onSendComment,
  });

  final VideoDetail detail;
  final VideoItem item;
  final PlaySource? currentSource;
  final String currentEpisodeLabel;
  final bool playing;
  final String updateLabel;
  final int sourceCount;
  final List<PlaySource> sources;
  final int sourceIndex;
  final ValueChanged<int> onSelectSource;
  final _PcDetailTab tab;
  final ValueChanged<_PcDetailTab> onTabChanged;
  final List<PlayEpisode> episodes;
  final int episodeIndex;
  final ValueChanged<int> onSelectEpisode;
  final bool favorite;
  final bool favoriteBusy;
  final VoidCallback onFavorite;
  final List<CommentItem> comments;
  final bool commentsLoading;
  final TextEditingController commentController;
  final bool commentSending;
  final VoidCallback onSendComment;

  @override
  Widget build(BuildContext context) {
    final tags = _tagsFor(detail);
    final actors = _splitNames(detail.actor);
    final director = _splitNames(detail.director);

    return SizedBox(
      width: 340,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: PcColors.sidebar,
          border: Border(left: BorderSide(color: PcColors.line)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Spacer(),
                  IconButton(
                    tooltip: favorite ? '已收藏' : '收藏',
                    onPressed: favoriteBusy ? null : onFavorite,
                    icon: favoriteBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            favorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: favorite
                                ? PcColors.danger
                                : PcColors.textSoft,
                          ),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 70,
                      height: 96,
                      child: PcNetworkImage(url: item.pic),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name.isNotEmpty ? item.name : '未命名影片',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: PcColors.text,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (detail.score > 0)
                              _Tag(
                                text: detail.score.toStringAsFixed(1),
                                color: PcColors.amber,
                              ),
                            if (detail.year.isNotEmpty) _Tag(text: detail.year),
                            if (detail.area.isNotEmpty) _Tag(text: detail.area),
                            if (detail.lang.isNotEmpty) _Tag(text: detail.lang),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final t in tags) _Tag(text: t)],
                ),
              ],
              if (actors.isNotEmpty || director.isNotEmpty) ...[
                const SizedBox(height: 12),
                if (director.isNotEmpty)
                  _PersonLine(label: '导演', names: director),
                if (actors.isNotEmpty)
                  _PersonLine(label: '主演 / 配音', names: actors),
              ],
              if (detail.content.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  detail.content,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: PcColors.textFaint,
                    fontSize: 12.5,
                    height: 1.5,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _Tabs(tab: tab, onTabChanged: onTabChanged),
              const SizedBox(height: 12),
              if (tab == _PcDetailTab.details) ...[
                _EpisodeHeader(
                  updateLabel: updateLabel,
                  total: episodes.length,
                  sources: sources,
                  sourceIndex: sourceIndex,
                  onSelectSource: onSelectSource,
                ),
                if (sources.length > 1) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (int i = 0; i < sources.length; i++)
                        _SourceChip(
                          label: sources[i].show.isNotEmpty
                              ? sources[i].show
                              : '线路${i + 1}',
                          selected: i == sourceIndex,
                          onTap: () => onSelectSource(i),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                if (episodes.isEmpty)
                  const Text(
                    '该线路暂无选集',
                    style: TextStyle(color: PcColors.textFaint, fontSize: 12.5),
                  )
                else
                  _EpisodeGrid8(
                    episodes: episodes,
                    episodeIndex: episodeIndex,
                    onSelectEpisode: onSelectEpisode,
                  ),
              ] else
                _DiscussionPanel(
                  comments: comments,
                  commentsLoading: commentsLoading,
                  commentController: commentController,
                  commentSending: commentSending,
                  onSendComment: onSendComment,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: (color ?? Colors.white).withValues(
          alpha: color != null ? 0.14 : 0.06,
        ),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: (color ?? Colors.white).withValues(
            alpha: color != null ? 0.3 : 0.10,
          ),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color ?? PcColors.textSoft,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PersonLine extends StatelessWidget {
  const _PersonLine({required this.label, required this.names});

  final String label;
  final List<String> names;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: RichText(
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          style: const TextStyle(
            color: PcColors.textFaint,
            fontSize: 12,
            height: 1.4,
          ),
          children: [
            TextSpan(
              text: '$label  ',
              style: const TextStyle(
                color: PcColors.textSoft,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(text: names.join(' / ')),
          ],
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.tab, required this.onTabChanged});

  final _PcDetailTab tab;
  final ValueChanged<_PcDetailTab> onTabChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: PcColors.line)),
      ),
      child: Row(
        children: [
          _TabButton(
            label: '详情',
            selected: tab == _PcDetailTab.details,
            onTap: () => onTabChanged(_PcDetailTab.details),
          ),
          _TabButton(
            label: '讨论',
            selected: tab == _PcDetailTab.discussion,
            onTap: () => onTabChanged(_PcDetailTab.discussion),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? PcColors.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? PcColors.text : PcColors.textFaint,
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _EpisodeHeader extends StatelessWidget {
  const _EpisodeHeader({
    required this.updateLabel,
    required this.total,
    required this.sources,
    required this.sourceIndex,
    required this.onSelectSource,
  });

  final String updateLabel;
  final int total;
  final List<PlaySource> sources;
  final int sourceIndex;
  final ValueChanged<int> onSelectSource;

  @override
  Widget build(BuildContext context) {
    final source = (sources.isNotEmpty && sourceIndex < sources.length)
        ? sources[sourceIndex]
        : null;
    final sourceName = source?.show ?? '';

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
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$updateLabel · 此源共 $total 条数据',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: PcColors.textFaint, fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(
                sourceName.isNotEmpty ? sourceName : '播放线路',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: PcColors.textFaint,
                  fontSize: 11.5,
                ),
              ),
            ),
            if (sources.length > 1)
              PopupMenuButton<int>(
                tooltip: '切换线路',
                initialValue: sourceIndex,
                onSelected: onSelectSource,
                itemBuilder: (context) => [
                  for (int i = 0; i < sources.length; i++)
                    PopupMenuItem<int>(
                      value: i,
                      child: Text(
                        sources[i].show.isNotEmpty
                            ? sources[i].show
                            : '线路${i + 1}',
                        style: TextStyle(
                          color: i == sourceIndex
                              ? PcColors.accent
                              : PcColors.text,
                          fontWeight: i == sourceIndex
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: PcColors.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: PcColors.line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '共 ${sources.length} 条线路',
                        style: const TextStyle(
                          color: PcColors.textSoft,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.unfold_more_rounded,
                        size: 14,
                        color: PcColors.textFaint,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _SourceChip extends StatelessWidget {
  const _SourceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? PcColors.accent.withValues(alpha: 0.16)
                : PcColors.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected
                  ? PcColors.accent.withValues(alpha: 0.5)
                  : PcColors.line,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? PcColors.accent : PcColors.textSoft,
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _EpisodeGrid8 extends StatelessWidget {
  const _EpisodeGrid8({
    required this.episodes,
    required this.episodeIndex,
    required this.onSelectEpisode,
  });

  final List<PlayEpisode> episodes;
  final int episodeIndex;
  final ValueChanged<int> onSelectEpisode;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 8,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 1.0,
      ),
      itemCount: episodes.length,
      itemBuilder: (context, index) {
        final selected = index == episodeIndex;
        final label = episodes[index].name.isNotEmpty
            ? episodes[index].name
            : '${index + 1}';
        return _EpisodeCell(
          label: label,
          selected: selected,
          onTap: () => onSelectEpisode(index),
        );
      },
    );
  }
}

class _EpisodeCell extends StatefulWidget {
  const _EpisodeCell({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_EpisodeCell> createState() => _EpisodeCellState();
}

class _EpisodeCellState extends State<_EpisodeCell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            color: selected
                ? PcColors.accent
                : (_hover ? PcColors.surfaceHover : PcColors.surface),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: selected
                  ? PcColors.accent
                  : (_hover
                        ? PcColors.accent.withValues(alpha: 0.4)
                        : PcColors.line),
            ),
          ),
          child: Center(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? const Color(0xFF00131A) : PcColors.textSoft,
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscussionPanel extends StatelessWidget {
  const _DiscussionPanel({
    required this.comments,
    required this.commentsLoading,
    required this.commentController,
    required this.commentSending,
    required this.onSendComment,
  });

  final List<CommentItem> comments;
  final bool commentsLoading;
  final TextEditingController commentController;
  final bool commentSending;
  final VoidCallback onSendComment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: commentController,
                minLines: 1,
                maxLines: 3,
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: '参与讨论...',
                  isDense: true,
                ),
                onSubmitted: (_) => onSendComment(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: commentSending ? null : onSendComment,
              child: commentSending
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('发送'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (commentsLoading)
          const Center(child: CircularProgressIndicator())
        else if (comments.isEmpty)
          const Text(
            '暂无讨论',
            style: TextStyle(color: PcColors.textFaint, fontSize: 12.5),
          )
        else
          for (final c in comments) _CommentTile(comment: c),
      ],
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.comment});

  final CommentItem comment;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: PcColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: PcColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: PcColors.accent.withValues(alpha: 0.18),
            child: comment.avatar.isNotEmpty
                ? ClipOval(child: PcNetworkImage(url: comment.avatar))
                : Text(
                    comment.name.isNotEmpty
                        ? comment.name.substring(0, 1)
                        : '?',
                    style: const TextStyle(
                      color: PcColors.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        comment.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: PcColors.textSoft,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      _formatTime(comment.time),
                      style: const TextStyle(
                        color: PcColors.textFaint,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  comment.content,
                  style: const TextStyle(
                    color: PcColors.text,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.playing,
    required this.canPrev,
    required this.canNext,
    required this.position,
    required this.duration,
    required this.volume,
    required this.danmakuController,
    required this.danmakuEnabled,
    required this.onToggleDanmaku,
    required this.onTogglePlay,
    required this.onPrev,
    required this.onNext,
    required this.onSeekBy,
    required this.onSeekTo,
    required this.onVolumeChanged,
    required this.onSendDanmaku,
    required this.onToggleFullscreen,
    required this.isFullscreen,
    required this.fmt,
  });

  final bool playing;
  final bool canPrev;
  final bool canNext;
  final Duration position;
  final Duration duration;
  final double volume;
  final TextEditingController danmakuController;
  final bool danmakuEnabled;
  final VoidCallback onToggleDanmaku;
  final VoidCallback onTogglePlay;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<Duration> onSeekBy;
  final ValueChanged<double> onSeekTo;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onSendDanmaku;
  final VoidCallback onToggleFullscreen;
  final bool isFullscreen;
  final String Function(Duration) fmt;

  @override
  Widget build(BuildContext context) {
    final maxMs = duration.inMilliseconds.toDouble();
    final posMs = position.inMilliseconds
        .toDouble()
        .clamp(0, maxMs <= 0 ? 0 : maxMs)
        .toDouble();

    return Container(
      height: 92,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        color: PcColors.sidebar,
        border: Border(top: BorderSide(color: PcColors.line)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          final showDanmakuInput = constraints.maxWidth >= 620;
          return Row(
            children: [
              _BarIcon(
                icon: Icons.skip_previous_rounded,
                onPressed: canPrev ? onPrev : null,
              ),
              _BarIcon(
                icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                onPressed: onTogglePlay,
                size: 30,
              ),
              _BarIcon(
                icon: Icons.skip_next_rounded,
                onPressed: canNext ? onNext : null,
              ),
              const SizedBox(width: 6),
              Text(
                '${fmt(Duration(milliseconds: posMs.round()))} / ${fmt(duration)}',
                style: const TextStyle(color: PcColors.textFaint, fontSize: 12),
              ),
              if (!compact) ...[
                const SizedBox(width: 8),
                _BarIcon(
                  icon: Icons.replay_10_rounded,
                  onPressed: () => onSeekBy(const Duration(seconds: -10)),
                ),
                _BarIcon(
                  icon: Icons.forward_10_rounded,
                  onPressed: () => onSeekBy(const Duration(seconds: 10)),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: Slider(
                  value: maxMs > 0 ? posMs : 0,
                  max: maxMs > 0 ? maxMs : 1,
                  onChanged: maxMs > 0 ? onSeekTo : null,
                ),
              ),
              const SizedBox(width: 8),
              if (showDanmakuInput)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: SizedBox(
                    width: 260,
                    child: _DanmakuBar(
                      controller: danmakuController,
                      enabled: danmakuEnabled,
                      onToggle: onToggleDanmaku,
                      onSend: onSendDanmaku,
                    ),
                  ),
                )
              else
                IconButton(
                  tooltip: danmakuEnabled ? '隐藏弹幕' : '显示弹幕',
                  onPressed: onToggleDanmaku,
                  icon: Icon(
                    danmakuEnabled
                        ? Icons.chat_bubble_rounded
                        : Icons.chat_bubble_outline_rounded,
                    color: danmakuEnabled
                        ? PcColors.accent
                        : PcColors.textFaint,
                    size: 18,
                  ),
                ),
              const SizedBox(width: 8),
              Icon(
                volume <= 0
                    ? Icons.volume_off_rounded
                    : (volume < 50
                          ? Icons.volume_down_rounded
                          : Icons.volume_up_rounded),
                color: PcColors.textFaint,
                size: 18,
              ),
              SizedBox(
                width: compact ? 72 : 96,
                child: Slider(
                  value: volume.clamp(0, 100).toDouble(),
                  max: 100,
                  onChanged: onVolumeChanged,
                ),
              ),
              _BarIcon(
                icon: isFullscreen
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                onPressed: onToggleFullscreen,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DanmakuBar extends StatelessWidget {
  const _DanmakuBar({
    required this.controller,
    required this.enabled,
    required this.onToggle,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onToggle;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: enabled ? '隐藏弹幕' : '显示弹幕',
          onPressed: onToggle,
          icon: Icon(
            enabled
                ? Icons.chat_bubble_rounded
                : Icons.chat_bubble_outline_rounded,
            color: enabled ? PcColors.accent : PcColors.textFaint,
            size: 18,
          ),
        ),
        Expanded(
          child: TextField(
            controller: controller,
            style: const TextStyle(fontSize: 13),
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => onSend(),
            decoration: const InputDecoration(
              hintText: '换个马甲发弹幕更刺激',
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(onPressed: onSend, child: const Text('发送')),
      ],
    );
  }
}

class _BarIcon extends StatelessWidget {
  const _BarIcon({required this.icon, required this.onPressed, this.size = 22});

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, color: Colors.white, size: size),
    );
  }
}

List<String> _tagsFor(VideoDetail d) {
  final out = <String>[];
  void add(dynamic value) {
    if (value == null) return;
    final text = value.toString().trim();
    if (text.isEmpty) return;
    for (final part in text.split(RegExp(r'[,，、/\s]+'))) {
      final t = part.trim();
      if (t.isNotEmpty && !out.contains(t)) out.add(t);
    }
  }

  add(d.raw['vod_class']);
  add(d.raw['vod_tag']);
  add(d.raw['type_name']);
  add(d.raw['vod_version']);
  add(d.raw['vod_lang']);
  if (d.area.isNotEmpty) add(d.area);
  return out.take(12).toList(growable: false);
}

List<String> _splitNames(String value) {
  return value
      .split(RegExp(r'[,，、/\s]+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList(growable: false);
}

String _formatTime(int time) {
  if (time <= 0) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(time * 1000);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
}

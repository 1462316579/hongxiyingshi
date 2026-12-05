import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/legacy.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/models/video.dart';
import 'pc_theme.dart';

/// PC 播放页：media_kit 内核 + 自定义控制条 + 键盘快捷键 + 全屏。
class PcPlayerPage extends StatefulWidget {
  const PcPlayerPage({
    super.key,
    required this.detail,
    this.sourceIndex = 0,
    this.episodeIndex = 0,
    this.drama = false,
  });

  final VideoDetail detail;
  final int sourceIndex;
  final int episodeIndex;
  final bool drama;

  @override
  State<PcPlayerPage> createState() => _PcPlayerPageState();
}

class _PcPlayerPageState extends State<PcPlayerPage> {
  final MobileApi _api = MobileApi.instance;
  late final Player _player;
  late final VideoController _controller;

  final List<StreamSubscription<dynamic>> _subs = [];

  int _sourceIndex = 0;
  int _episodeIndex = 0;

  bool _resolving = true;
  bool _error = false;
  String? _errorMessage;

  bool _playing = false;
  bool _buffering = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _volume = 80;
  double? _dragValue;
  bool _isFullscreen = false;

  @override
  void initState() {
    super.initState();
    _sourceIndex = widget.sourceIndex.clamp(0, _sources.length - 1);
    _episodeIndex = widget.episodeIndex.clamp(0, _episodes.length - 1);
    _player = Player();
    _controller = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: false,
      ),
    );
    _subs.addAll([
      _player.stream.playing.listen((v) {
        if (mounted) setState(() => _playing = v);
      }),
      _player.stream.position.listen((v) {
        if (mounted) setState(() => _position = v);
      }),
      _player.stream.duration.listen((v) {
        if (mounted) setState(() => _duration = v);
      }),
      _player.stream.volume.listen((v) {
        if (mounted) setState(() => _volume = v);
      }),
      _player.stream.buffering.listen((v) {
        if (mounted) setState(() => _buffering = v);
      }),
      _player.stream.completed.listen((completed) {
        if (completed && _canNext) _nextEpisode();
      }),
    ]);
    _openCurrent();
  }

  @override
  void dispose() {
    if (_isFullscreen) {
      windowManager.setFullScreen(false).catchError((_) {});
    }
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  List<PlaySource> get _sources => widget.detail.playSources;

  PlaySource? get _currentSource {
    if (_sources.isEmpty) return null;
    return _sources[_sourceIndex.clamp(0, _sources.length - 1)];
  }

  List<PlayEpisode> get _episodes => _currentSource?.episodes ?? const [];

  bool get _canNext => _episodeIndex < _episodes.length - 1;
  bool get _canPrev => _episodeIndex > 0;

  Future<void> _openCurrent() async {
    setState(() {
      _resolving = true;
      _error = false;
      _errorMessage = null;
      _position = Duration.zero;
      _duration = Duration.zero;
    });

    final source = _currentSource;
    final episode = _episodes.isNotEmpty ? _episodes[_episodeIndex] : null;
    if (source == null || episode == null) {
      setState(() {
        _resolving = false;
        _error = true;
        _errorMessage = '没有可用的播放地址';
      });
      _reportPlayFail(source, episode);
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
        customParseUrl: source.needsParse ? source.parseUrl : null,
        needsParse: needsParse,
      );
      if (!mounted) return;
      if (url == null || url.trim().isEmpty) {
        throw Exception('解析失败，没有可用的播放地址');
      }
      final uri = Uri.tryParse(url.trim());
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        throw StateError('播放地址无效或未解析成功');
      }
      final headers = <String, String>{
        if (source.referer.isNotEmpty) 'Referer': source.referer,
      };
      await _player.open(
        Media(url, httpHeaders: headers.isEmpty ? null : headers),
        play: false,
      );
      await _player.setVolume(_volume);
      _reportHistory();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _errorMessage = error.toString();
      });
      _reportPlayFail(source, episode);
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  Future<void> _reportHistory() async {
    try {
      await _api.addHistory(
        vodId: widget.detail.item.id,
        mid: widget.drama ? 13 : 1,
        episodeIndex: _episodeIndex,
        playSource: _currentSource?.code ?? '',
      );
    } catch (_) {}
  }

  void _reportPlayFail(PlaySource? source, PlayEpisode? episode) {
    final id = widget.detail.item.id;
    if (id <= 0) return;
    _api.reportPlayFail(
      vodId: id,
      vodName: widget.detail.item.name,
      vodSid: _sourceIndex + 1,
      vodNid: _episodeIndex + 1,
      playFrom: source?.code ?? '',
      mid: widget.drama ? 13 : 1,
    );
  }

  void _setSource(int index) {
    if (index == _sourceIndex) return;
    setState(() {
      _sourceIndex = index;
      _episodeIndex = 0;
    });
    _openCurrent();
  }

  void _setEpisode(int index) {
    if (index == _episodeIndex || index < 0 || index >= _episodes.length) {
      return;
    }
    setState(() => _episodeIndex = index);
    _openCurrent();
  }

  void _nextEpisode() {
    if (_canNext) _setEpisode(_episodeIndex + 1);
  }

  void _prevEpisode() {
    if (_canPrev) _setEpisode(_episodeIndex - 1);
  }

  Future<void> _togglePlay() async {
    await _player.playOrPause();
  }

  Future<void> _seekBy(Duration delta) async {
    final target = _position + delta;
    final maxMs = _duration.inMilliseconds;
    final clamped = target.inMilliseconds.clamp(
      0,
      maxMs <= 0 ? 1 << 62 : maxMs,
    );
    await _player.seek(Duration(milliseconds: clamped));
  }

  Future<void> _setVolume(double v) async {
    final clamped = v.clamp(0, 100).toDouble();
    setState(() => _volume = clamped);
    await _player.setVolume(clamped);
  }

  Future<void> _toggleFullscreen() async {
    try {
      final next = !_isFullscreen;
      await windowManager.setFullScreen(next);
      if (mounted) setState(() => _isFullscreen = next);
    } catch (_) {}
  }

  void _onScrollVolume(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    // 滚轮向上 = 音量加大；向下 = 音量减小。
    _setVolume(_volume + (dy < 0 ? 5 : -5));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final isKeyDown = event is KeyDownEvent;
    if (key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.mediaPlayPause) {
      if (!isKeyDown) return KeyEventResult.ignored;
      _togglePlay();
      return KeyEventResult.handled;
    }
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
    if (!isKeyDown) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.keyF) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyN) {
      _nextEpisode();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyP) {
      _prevEpisode();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && _isFullscreen) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (h > 0) return '$h:$m:$s';
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.detail.item.name;
    final sourceLabel = _currentSource?.show ?? '';
    final epLabel = _episodes.isNotEmpty
        ? (_episodes[_episodeIndex].name.isNotEmpty
              ? _episodes[_episodeIndex].name
              : '第${_episodeIndex + 1}集')
        : '';

    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: Column(
          children: [
            _PlayerTopBar(
              title: title,
              subtitle: [
                if (sourceLabel.isNotEmpty) sourceLabel,
                if (epLabel.isNotEmpty) epLabel,
              ].join(' · '),
              episodes: _episodes,
              episodeIndex: _episodeIndex,
              onBack: () => Navigator.of(context).maybePop(),
              onSelectEpisode: _setEpisode,
              onToggleFullscreen: _toggleFullscreen,
              isFullscreen: _isFullscreen,
              sources: _sources,
              sourceIndex: _sourceIndex,
              onSelectSource: _setSource,
            ),
            Expanded(
              child: Listener(
                onPointerSignal: _onScrollVolume,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _togglePlay,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Video(
                        controller: _controller,
                        controls: NoVideoControls,
                        fill: Colors.black,
                        fit: BoxFit.contain,
                      ),
                      if (_buffering || _resolving)
                        const Center(child: CircularProgressIndicator()),
                      if (_error)
                        _ErrorOverlay(
                          message: _errorMessage ?? '播放失败',
                          onRetry: _openCurrent,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            _PlayerControls(
              playing: _playing,
              canPrev: _canPrev,
              canNext: _canNext,
              position: _position,
              duration: _duration,
              dragValue: _dragValue,
              volume: _volume,
              onTogglePlay: _togglePlay,
              onPrev: _prevEpisode,
              onNext: _nextEpisode,
              onSeek: (v) => _player.seek(Duration(milliseconds: v.round())),
              onDragChanged: (v) => setState(() => _dragValue = v),
              onDragEnd: (v) {
                _player.seek(Duration(milliseconds: v.round()));
                setState(() => _dragValue = null);
              },
              onSeekBy: _seekBy,
              onVolumeChanged: _setVolume,
              onToggleFullscreen: _toggleFullscreen,
              isFullscreen: _isFullscreen,
              fmt: _fmt,
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerTopBar extends StatelessWidget {
  const _PlayerTopBar({
    required this.title,
    required this.subtitle,
    required this.episodes,
    required this.episodeIndex,
    required this.onBack,
    required this.onSelectEpisode,
    required this.onToggleFullscreen,
    required this.isFullscreen,
    required this.sources,
    required this.sourceIndex,
    required this.onSelectSource,
  });

  final String title;
  final String subtitle;
  final List<PlayEpisode> episodes;
  final int episodeIndex;
  final VoidCallback onBack;
  final ValueChanged<int> onSelectEpisode;
  final VoidCallback onToggleFullscreen;
  final bool isFullscreen;
  final List<PlaySource> sources;
  final int sourceIndex;
  final ValueChanged<int> onSelectSource;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.85), Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: '返回',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
              ],
            ),
          ),
          if (sources.length > 1)
            PopupMenuButton<int>(
              tooltip: '切换线路',
              color: PcColors.surface,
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
                      ),
                    ),
                  ),
              ],
              child: _BarChip(
                text: sources[sourceIndex].show.isNotEmpty
                    ? sources[sourceIndex].show
                    : '线路${sourceIndex + 1}',
                icon: Icons.route_rounded,
              ),
            ),
          if (episodes.length > 1) ...[
            const SizedBox(width: 8),
            PopupMenuButton<int>(
              tooltip: '选集',
              color: PcColors.surface,
              onSelected: onSelectEpisode,
              itemBuilder: (context) => [
                for (int i = 0; i < episodes.length; i++)
                  PopupMenuItem<int>(
                    value: i,
                    child: Text(
                      episodes[i].name.isNotEmpty
                          ? episodes[i].name
                          : '第${i + 1}集',
                      style: TextStyle(
                        color: i == episodeIndex
                            ? PcColors.accent
                            : PcColors.text,
                      ),
                    ),
                  ),
              ],
              child: _BarChip(
                text: episodes[episodeIndex].name.isNotEmpty
                    ? episodes[episodeIndex].name
                    : '第${episodeIndex + 1}集',
                icon: Icons.list_rounded,
              ),
            ),
          ],
          IconButton(
            tooltip: isFullscreen ? '退出全屏' : '全屏',
            onPressed: onToggleFullscreen,
            icon: Icon(
              isFullscreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _BarChip extends StatelessWidget {
  const _BarChip({required this.text, required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerControls extends StatelessWidget {
  const _PlayerControls({
    required this.playing,
    required this.canPrev,
    required this.canNext,
    required this.position,
    required this.duration,
    required this.dragValue,
    required this.volume,
    required this.onTogglePlay,
    required this.onPrev,
    required this.onNext,
    required this.onSeek,
    required this.onDragChanged,
    required this.onDragEnd,
    required this.onSeekBy,
    required this.onVolumeChanged,
    required this.onToggleFullscreen,
    required this.isFullscreen,
    required this.fmt,
  });

  final bool playing;
  final bool canPrev;
  final bool canNext;
  final Duration position;
  final Duration duration;
  final double? dragValue;
  final double volume;
  final VoidCallback onTogglePlay;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<double> onSeek;
  final ValueChanged<double> onDragChanged;
  final ValueChanged<double> onDragEnd;
  final ValueChanged<Duration> onSeekBy;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onToggleFullscreen;
  final bool isFullscreen;
  final String Function(Duration) fmt;

  @override
  Widget build(BuildContext context) {
    final maxMs = duration.inMilliseconds.toDouble();
    final posMs = ((dragValue ?? position.inMilliseconds.toDouble()).clamp(
      0,
      maxMs <= 0 ? 0 : maxMs,
    )).toDouble();
    final canSeek = maxMs > 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      color: Colors.black,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                fmt(Duration(milliseconds: posMs.round())),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              Expanded(
                child: Slider(
                  value: canSeek ? posMs : 0,
                  max: canSeek ? maxMs : 1,
                  onChanged: canSeek ? onDragChanged : null,
                  onChangeEnd: canSeek ? onDragEnd : null,
                ),
              ),
              Text(
                fmt(duration),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                tooltip: '上一集',
                onPressed: canPrev ? onPrev : null,
                icon: const Icon(
                  Icons.skip_previous_rounded,
                  color: Colors.white,
                ),
              ),
              IconButton(
                tooltip: '快退 10 秒',
                onPressed: () => onSeekBy(const Duration(seconds: -10)),
                icon: const Icon(Icons.replay_10_rounded, color: Colors.white),
              ),
              IconButton(
                tooltip: playing ? '暂停' : '播放',
                onPressed: onTogglePlay,
                icon: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              IconButton(
                tooltip: '快进 10 秒',
                onPressed: () => onSeekBy(const Duration(seconds: 10)),
                icon: const Icon(Icons.forward_10_rounded, color: Colors.white),
              ),
              IconButton(
                tooltip: '下一集',
                onPressed: canNext ? onNext : null,
                icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
              ),
              const Spacer(),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    volume <= 0
                        ? Icons.volume_off_rounded
                        : (volume < 50
                              ? Icons.volume_down_rounded
                              : Icons.volume_up_rounded),
                    color: Colors.white70,
                    size: 18,
                  ),
                  SizedBox(
                    width: 110,
                    child: Slider(
                      value: volume.clamp(0, 100).toDouble(),
                      max: 100,
                      onChanged: onVolumeChanged,
                    ),
                  ),
                ],
              ),
              IconButton(
                tooltip: isFullscreen ? '退出全屏' : '全屏',
                onPressed: onToggleFullscreen,
                icon: Icon(
                  isFullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            '空格 播放/暂停 · ←/→ 快退/快进 · ↑/↓ 音量 · N/P 下一集/上一集 · F 全屏',
            style: TextStyle(color: Colors.white38, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _ErrorOverlay extends StatelessWidget {
  const _ErrorOverlay({required this.message, required this.onRetry});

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
              size: 44,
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

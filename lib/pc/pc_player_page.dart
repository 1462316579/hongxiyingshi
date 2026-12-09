import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/legacy.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/models/video.dart';
import '../mobile/reference/page/models/mediakit_video_controller.dart';
import 'pc_play_resolver.dart';
import 'pc_theme.dart';

/// PC 播放页：与移动端同款 media_kit 播放内核（MediaKitVideoController）。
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
  late final PcPlayResolver _resolver = PcPlayResolver(_api);
  late final MediaKitVideoController _controller;
  StreamSubscription<bool>? _completedSub;
  final FocusNode _focusNode = FocusNode(debugLabel: 'pc_player');

  int _sourceIndex = 0;
  int _episodeIndex = 0;

  bool _resolving = true;
  String? _errorMessage;
  double? _dragValue;
  bool _isFullscreen = false;

  @override
  void initState() {
    super.initState();
    _sourceIndex = widget.sourceIndex.clamp(0, _safeSources.length - 1);
    _episodeIndex = widget.episodeIndex.clamp(0, _episodes.length - 1);
    _controller = MediaKitVideoController();
    _controller.addListener(_onValue);
    _completedSub = _controller.completedStream.listen((completed) {
      if (completed && _canNext) _nextEpisode();
    });
    _openCurrent();
  }

  void _onValue() {
    if (mounted) setState(() {});
  }

  List<PlaySource> get _safeSources =>
      widget.detail.playSources.isEmpty ? const [] : widget.detail.playSources;

  PlaySource? get _source =>
      _safeSources.isEmpty ? null : _safeSources[_sourceIndex];

  List<PlayEpisode> get _episodes => _source?.episodes ?? const [];

  PlayEpisode? get _episode =>
      _episodes.isEmpty ? null : _episodes[_episodeIndex];

  bool get _canPrev => _episodeIndex > 0;
  bool get _canNext => _episodeIndex < _episodes.length - 1;

  Future<void> _openCurrent() async {
    final source = _source;
    final episode = _episode;
    if (source == null || episode == null) {
      setState(() {
        _resolving = false;
        _errorMessage = '没有可播放的剧集';
      });
      return;
    }

    setState(() {
      _resolving = true;
      _errorMessage = null;
      _dragValue = null;
    });

    try {
      final raw = episode.url;
      // 按后端播放器解析状态对接：开启用解析接口，关闭直连。
      final needsParse = source.needsParse;
      final resolved = await _resolver.resolve(
        rawUrl: raw,
        playFromCode: source.code,
        sourceNeedsParse: needsParse,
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
      await _controller.open(
        url,
        headers: resolved.headers.isEmpty ? null : resolved.headers,
        play: false,
      );
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _prevEpisode() {
    if (!_canPrev) return;
    setState(() => _episodeIndex -= 1);
    _openCurrent();
  }

  void _nextEpisode() {
    if (!_canNext) return;
    setState(() => _episodeIndex += 1);
    _openCurrent();
  }

  void _switchSource(int index) {
    if (index == _sourceIndex) return;
    setState(() {
      _sourceIndex = index;
      _episodeIndex = 0;
    });
    _openCurrent();
  }

  void _selectEpisode(int index) {
    if (index == _episodeIndex) return;
    setState(() => _episodeIndex = index);
    _openCurrent();
  }

  Future<void> _toggleFullscreen() async {
    final next = !_isFullscreen;
    await windowManager.setFullScreen(next);
    if (mounted) setState(() => _isFullscreen = next);
  }

  String _format(Duration d) {
    final total = d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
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
      _controller.playOrPause();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      final target = _controller.value.position - const Duration(seconds: 10);
      _controller.seekTo(target < Duration.zero ? Duration.zero : target);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      final dur = _controller.value.duration;
      final target = _controller.value.position + const Duration(seconds: 10);
      _controller.seekTo(target > dur ? dur : target);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _controller.setVolume((_controller.value.volume + 5).clamp(0, 100));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _controller.setVolume((_controller.value.volume - 5).clamp(0, 100));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF || key == LogicalKeyboardKey.enter) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && _isFullscreen) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _completedSub?.cancel();
    _controller.removeListener(_onValue);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final source = _source;
    final episode = _episode;
    final value = _controller.value;
    final durationMs = value.duration.inMilliseconds.toDouble();
    final positionMs = (_dragValue ?? value.position.inMilliseconds.toDouble())
        .clamp(0.0, durationMs > 0 ? durationMs : 0.0)
        .toDouble();

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _focusNode.requestFocus,
        child: Container(
          color: PcColors.bg,
          padding: const EdgeInsets.all(24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () async {
                            if (_isFullscreen) await _toggleFullscreen();
                            if (context.mounted)
                              Navigator.of(context).maybePop();
                          },
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${widget.detail.item.name} · ${episode?.name ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: PcColors.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Container(
                          color: Colors.black,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Positioned.fill(
                                child: _controller.buildView(
                                  fit: BoxFit.contain,
                                  aspectRatio: value.aspectRatio,
                                ),
                              ),
                              if (_resolving ||
                                  (value.isBuffering && !_resolving))
                                Image.asset(
                                  'assets/image/loading.gif',
                                  width: 96,
                                  height: 96,
                                  fit: BoxFit.contain,
                                ),
                              if (_errorMessage != null)
                                Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.error_outline_rounded,
                                        color: Colors.white70,
                                        size: 40,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        _errorMessage!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      FilledButton(
                                        onPressed: _openCurrent,
                                        child: const Text('重试'),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildControls(value, positionMs, durationMs),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              SizedBox(width: 360, child: _buildSidePanel(source)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControls(dynamic value, double positionMs, double durationMs) {
    final duration = value.duration as Duration;
    final position = value.position as Duration;
    final playing = value.isPlaying as bool;
    final volume = (value.volume as double).clamp(0.0, 100.0);
    final speed = (value.playbackSpeed as double?) ?? 1.0;
    final speedLabel = speed == speed.roundToDouble()
        ? '${speed.toStringAsFixed(1)}x'
        : '${speed}x';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: PcColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: PcColors.line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                _format(position),
                style: const TextStyle(color: PcColors.textSoft, fontSize: 12),
              ),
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
                  ),
                  child: Slider(
                    value: positionMs,
                    min: 0,
                    max: durationMs > 0 ? durationMs : 1,
                    onChanged: durationMs <= 0
                        ? null
                        : (v) => setState(() => _dragValue = v),
                    onChangeEnd: durationMs <= 0
                        ? null
                        : (v) {
                            setState(() => _dragValue = null);
                            _controller.seekTo(
                              Duration(milliseconds: v.round()),
                            );
                          },
                  ),
                ),
              ),
              Text(
                _format(duration),
                style: const TextStyle(color: PcColors.textSoft, fontSize: 12),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                onPressed: _canPrev ? _prevEpisode : null,
                icon: const Icon(Icons.skip_previous_rounded),
                tooltip: '上一集',
              ),
              IconButton(
                onPressed: () => _controller.playOrPause(),
                icon: Icon(
                  playing
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_fill_rounded,
                ),
                iconSize: 36,
                color: PcColors.accent,
                tooltip: playing ? '暂停' : '播放',
              ),
              IconButton(
                onPressed: _canNext ? _nextEpisode : null,
                icon: const Icon(Icons.skip_next_rounded),
                tooltip: '下一集',
              ),
              const SizedBox(width: 12),
              _VolumeHoverControl(
                volume: volume,
                onChanged: (v) => _controller.setVolume(v),
                dark: false,
              ),
              const SizedBox(width: 8),
              _SpeedButton(
                speed: speed,
                label: speedLabel,
                onSelected: (v) => _controller.setPlaybackSpeed(v),
                dark: false,
              ),
              const Spacer(),
              IconButton(
                onPressed: _toggleFullscreen,
                icon: Icon(
                  _isFullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                ),
                tooltip: _isFullscreen ? '退出全屏' : '全屏',
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            '快捷键：空格 播放/暂停 · 左右 快退/快进10秒 · 上下 音量 · F/Enter 全屏 · Esc 退出全屏',
            style: TextStyle(fontSize: 11, color: PcColors.textSoft),
          ),
        ],
      ),
    );
  }

  Widget _buildSidePanel(PlaySource? source) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: PcColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: PcColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '播放源',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: PcColors.text,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _safeSources.length; i++)
                ChoiceChip(
                  label: Text(_safeSources[i].show),
                  selected: i == _sourceIndex,
                  onSelected: (_) => _switchSource(i),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            '选集（${_episodes.length}）',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: PcColors.text,
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.8,
              ),
              itemCount: _episodes.length,
              itemBuilder: (context, index) {
                final selected = index == _episodeIndex;
                return InkWell(
                  onTap: () => _selectEpisode(index),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? PcColors.accentDeep
                          : PcColors.surfaceHover,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected ? PcColors.accentDeep : PcColors.line,
                      ),
                    ),
                    child: Text(
                      _episodes[index].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : PcColors.text,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeedButton extends StatelessWidget {
  const _SpeedButton({
    required this.speed,
    required this.label,
    required this.onSelected,
    this.dark = true,
  });

  final double speed;
  final String label;
  final ValueChanged<double> onSelected;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final color = dark ? Colors.white : PcColors.text;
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
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _VolumeHoverControl extends StatefulWidget {
  const _VolumeHoverControl({
    required this.volume,
    required this.onChanged,
    this.dark = true,
  });

  final double volume;
  final ValueChanged<double> onChanged;
  final bool dark;

  @override
  State<_VolumeHoverControl> createState() => _VolumeHoverControlState();
}

class _VolumeHoverControlState extends State<_VolumeHoverControl> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final iconColor = widget.dark ? Colors.white : PcColors.textSoft;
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
            icon: Icon(icon, color: iconColor, size: 22),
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

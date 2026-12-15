import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vlc_player/vlc_player.dart';

/// 与页面自定义控件兼容的播放器状态（对齐原 video_player 字段）。
class PlayerValue {
  final bool isInitialized;
  final Duration position;
  final Duration duration;
  final bool isPlaying;
  final bool hasError;
  final String? errorDescription;
  final double aspectRatio;
  final double playbackSpeed;
  final double volume;
  final bool isBuffering;
  final bool isCompleted;

  const PlayerValue({
    this.isInitialized = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isPlaying = false,
    this.hasError = false,
    this.errorDescription,
    this.aspectRatio = 16 / 9,
    this.playbackSpeed = 1.0,
    this.volume = 100.0,
    this.isBuffering = false,
    this.isCompleted = false,
  });

  PlayerValue copyWith({
    bool? isInitialized,
    Duration? position,
    Duration? duration,
    bool? isPlaying,
    bool? hasError,
    String? errorDescription,
    bool clearErrorDescription = false,
    double? aspectRatio,
    double? playbackSpeed,
    double? volume,
    bool? isBuffering,
    bool? isCompleted,
  }) {
    return PlayerValue(
      isInitialized: isInitialized ?? this.isInitialized,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      isPlaying: isPlaying ?? this.isPlaying,
      hasError: hasError ?? this.hasError,
      errorDescription: clearErrorDescription
          ? null
          : (errorDescription ?? this.errorDescription),
      aspectRatio: aspectRatio ?? this.aspectRatio,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      volume: volume ?? this.volume,
      isBuffering: isBuffering ?? this.isBuffering,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }
}

/// 使用 vlc_player 作为播放内核的控制器。
/// 对外保持与旧控制器相同的公开方法，减少页面改动。
class VlcVideoController extends ValueNotifier<PlayerValue> {
  VlcVideoController({bool tvMode = false, dynamic configuration})
    : super(const PlayerValue());

  VlcPlayerController? _vlc;
  String _currentUrl = '';
  bool _disposed = false;
  Future<void>? _disposeFuture;
  final StreamController<bool> _completedController =
      StreamController<bool>.broadcast();

  Stream<bool> get completedStream => _completedController.stream;
  String get currentUrl => _currentUrl;

  // 兼容旧代码访问
  dynamic get player => _vlc;
  dynamic get videoController => _vlc;

  Future<void> open(
    String url, {
    Map<String, String>? headers,
    String? forcedFormat,
    bool play = false,
  }) async {
    if (_disposed) return;
    _currentUrl = url;
    value = const PlayerValue(isBuffering: true);

    final old = _vlc;
    _vlc = null;
    if (old != null) {
      try {
        old.removeListener(_onVlcChanged);
        await old.stop();
        old.dispose();
      } catch (_) {}
    }

    final controller = VlcPlayerController();
    _vlc = controller;
    controller.addListener(_onVlcChanged);

    final source = VlcMediaSource(
      uri: Uri.parse(url),
      httpHeaders: headers ?? const <String, String>{},
    );
    await controller.setMedia(source, autoPlay: play);

    // 等待 ready/尺寸信息，避免上层认为未初始化。
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (!_disposed && DateTime.now().isBefore(deadline)) {
      final v = controller.value;
      if (v.hasError) {
        throw Exception(v.errorDescription ?? 'VLC 打开失败 ($_currentUrl)');
      }
      final ready =
          v.isReady ||
          v.duration > Duration.zero ||
          (v.videoSize?.width ?? 0) > 0;
      if (ready) {
        _syncFromVlc();
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (_disposed) return;
    _syncFromVlc();
    if (!value.isInitialized && !value.hasError) {
      value = value.copyWith(isInitialized: true);
    }
  }

  void _onVlcChanged() {
    if (_disposed) return;
    _syncFromVlc();
    final v = _vlc?.value;
    if (v != null &&
        v.state == VlcPlaybackState.ended &&
        !_completedController.isClosed) {
      _completedController.add(true);
    }
  }

  void _syncFromVlc() {
    final v = _vlc?.value;
    if (v == null) return;
    final size = v.videoSize;
    final ratio = (size != null && size.width > 0 && size.height > 0)
        ? size.width / size.height
        : value.aspectRatio;
    final initialized =
        v.isReady ||
        v.duration > Duration.zero ||
        v.state == VlcPlaybackState.playing ||
        v.state == VlcPlaybackState.paused ||
        v.state == VlcPlaybackState.buffering;
    final completed = v.state == VlcPlaybackState.ended ||
        (v.duration > Duration.zero && v.position >= v.duration - const Duration(milliseconds: 300));
    value = value.copyWith(
      isInitialized: initialized,
      position: v.position,
      duration: v.duration,
      isPlaying: v.isPlaying,
      hasError: v.hasError,
      errorDescription: v.errorDescription,
      clearErrorDescription: !v.hasError,
      aspectRatio: ratio,
      playbackSpeed: v.playbackSpeed,
      volume: v.volume.toDouble().clamp(0, 100),
      isBuffering: v.isBuffering,
      isCompleted: completed,
    );
  }

  Future<void> play() async {
    if (_disposed) return;
    await _vlc?.play();
  }

  Future<void> pause() async {
    if (_disposed) return;
    await _vlc?.pause();
  }

  Future<void> playOrPause() async {
    final v = _vlc;
    if (v == null || _disposed) return;
    if (v.value.isPlaying) {
      await v.pause();
    } else {
      await v.play();
    }
  }

  Future<void> seekTo(Duration position) async {
    if (_disposed) return;
    await _vlc?.seekTo(position);
    value = value.copyWith(position: position);
  }

  Future<void> setPlaybackSpeed(double speed) async {
    if (_disposed) return;
    await _vlc?.setPlaybackSpeed(speed);
    value = value.copyWith(playbackSpeed: speed);
  }

  Future<void> setLooping(bool looping) async {
    // vlc_player wrapper: looping not wired; keep API compatibility.
  }

  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    final clamped = volume.clamp(0, 100).toInt();
    await _vlc?.setVolume(clamped);
    value = value.copyWith(volume: clamped.toDouble());
  }

  /// 渲染视频画面；缓冲时显示统一的 loading.gif。
  Widget buildView({BoxFit fit = BoxFit.contain, double? aspectRatio}) {
    var ratio = aspectRatio ?? value.aspectRatio;
    if (!ratio.isFinite || ratio <= 0) ratio = 16 / 9;
    final controller = _vlc;
    if (controller == null) {
      return AspectRatio(
        aspectRatio: ratio,
        child: const ColoredBox(color: Colors.black),
      );
    }

    final vlcFit = switch (fit) {
      BoxFit.cover => VlcVideoFit.cover,
      BoxFit.fill || BoxFit.fitWidth || BoxFit.fitHeight => VlcVideoFit.fill,
      BoxFit.none => VlcVideoFit.none,
      _ => VlcVideoFit.contain,
    };

    final showBuffering = value.isInitialized && value.isBuffering;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: Colors.black,
          child: VlcPlayer(
            controller: controller,
            backgroundColor: Colors.black,
            fit: vlcFit,
          ),
        ),
        if (showBuffering)
          const Center(
            child: IgnorePointer(
              child: Image(
                image: AssetImage('assets/image/loading.gif'),
                width: 56,
                height: 56,
                fit: BoxFit.contain,
              ),
            ),
          ),
      ],
    );
  }

  Future<void> disposeSafely() {
    final existing = _disposeFuture;
    if (existing != null) return existing;
    final future = _disposeInternal();
    _disposeFuture = future;
    return future;
  }

  Future<void> _disposeInternal() async {
    if (_disposed) return;
    _disposed = true;
    final c = _vlc;
    _vlc = null;
    try {
      c?.removeListener(_onVlcChanged);
    } catch (_) {}
    try {
      await c?.stop();
    } catch (_) {}
    try {
      c?.dispose();
    } catch (_) {}
    if (!_completedController.isClosed) {
      await _completedController.close();
    }
  }

  @override
  void dispose() {
    unawaited(disposeSafely());
    super.dispose();
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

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

/// 使用 media_kit 作为播放内核的控制器。
/// 保持旧类名/方法签名，减少页面改动。
class VlcVideoController extends ValueNotifier<PlayerValue> {
  VlcVideoController({bool tvMode = false, dynamic configuration})
    : super(const PlayerValue());

  Player? _player;
  VideoController? _videoController;
  String _currentUrl = '';
  bool _disposed = false;
  Future<void>? _disposeFuture;
  final StreamController<bool> _completedController =
      StreamController<bool>.broadcast();
  final List<StreamSubscription<dynamic>> _subs = [];

  Stream<bool> get completedStream => _completedController.stream;
  String get currentUrl => _currentUrl;

  // 兼容旧代码访问
  dynamic get player => _player;
  dynamic get videoController => _videoController;

  Future<void> open(
    String url, {
    Map<String, String>? headers,
    String? forcedFormat,
    bool play = false,
    Duration? start,
  }) async {
    if (_disposed) return;
    _currentUrl = url;
    value = const PlayerValue(isBuffering: true);

    await _disposePlayerOnly();

    final player = Player();
    final vc = VideoController(player);
    _player = player;
    _videoController = vc;

    // Allow disguised HLS segments (e.g. .png/.jpg in m3u8 playlists).
    // Some sources return m3u8 whose segments use image extensions.
    try {
      final platform = player.platform;
      if (platform != null) {
        final dynamic p = platform;
        await p.setProperty('demuxer-lavf-o', 'allowed_extensions=ALL');
        // 更激进的缓冲/网络参数，减少“00:00 久等/播1秒卡住”
        await p.setProperty('cache', 'yes');
        await p.setProperty('cache-secs', '30');
        await p.setProperty('demuxer-max-bytes', '67108864');
        await p.setProperty('demuxer-max-back-bytes', '33554432');
        await p.setProperty('demuxer-readahead-secs', '20');
        await p.setProperty('network-timeout', '20');
        await p.setProperty('stream-reconnect', 'yes');
      }
    } catch (_) {}

    _subs.add(
      player.stream.playing.listen((v) {
        if (_disposed) return;
        value = value.copyWith(
          isPlaying: v,
          isInitialized: true,
          isBuffering: v ? false : value.isBuffering,
        );
      }),
    );
    _subs.add(
      player.stream.position.listen((v) {
        if (_disposed) return;
        value = value.copyWith(position: v, isInitialized: true);
      }),
    );
    _subs.add(
      player.stream.duration.listen((v) {
        if (_disposed) return;
        if (v > Duration.zero) {
          value = value.copyWith(duration: v, isInitialized: true);
        }
      }),
    );
    _subs.add(
      player.stream.buffering.listen((v) {
        if (_disposed) return;
        value = value.copyWith(isBuffering: v);
      }),
    );
    _subs.add(
      player.stream.width.listen((w) {
        if (_disposed) return;
        _updateAspect();
      }),
    );
    _subs.add(
      player.stream.height.listen((h) {
        if (_disposed) return;
        _updateAspect();
      }),
    );
    _subs.add(
      player.stream.completed.listen((done) {
        if (_disposed) return;
        if (done) {
          value = value.copyWith(isCompleted: true, isPlaying: false);
          if (!_completedController.isClosed) _completedController.add(true);
        } else {
          value = value.copyWith(isCompleted: false);
        }
      }),
    );
    _subs.add(
      player.stream.error.listen((err) {
        if (_disposed) return;
        if (err.isNotEmpty) {
          value = value.copyWith(
            hasError: true,
            errorDescription: err,
            isBuffering: false,
          );
        }
      }),
    );
    _subs.add(
      player.stream.rate.listen((r) {
        if (_disposed) return;
        value = value.copyWith(playbackSpeed: r);
      }),
    );
    _subs.add(
      player.stream.volume.listen((v) {
        if (_disposed) return;
        value = value.copyWith(volume: v.toDouble());
      }),
    );

    try {
      final mergedHeaders = <String, String>{
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36',
        'Accept': '*/*',
        'Connection': 'keep-alive',
        ...?headers,
      };
      await player.open(
        Media(
          url,
          httpHeaders: mergedHeaders,
          start: (start != null && start.inMilliseconds > 0) ? start : null,
        ),
        play: play,
      );
      if (_disposed) return;
      _updateAspect();
      final d = player.state.duration;
      if (d > Duration.zero) {
        value = value.copyWith(duration: d, isInitialized: true);
      } else if (!value.isInitialized) {
        value = value.copyWith(isInitialized: true);
      }
      _scheduleDurationRefresh(player);
    } catch (e) {
      if (_disposed) return;
      // open 失败时保留错误信息给上层，但不要把已缓冲可播状态误判成致命错误
      final msg = e.toString();
      final alreadyPlaying = player.state.playing;
      if (alreadyPlaying) {
        value = value.copyWith(isInitialized: true, isBuffering: false);
      } else {
        value = value.copyWith(
          hasError: true,
          errorDescription: msg,
          isBuffering: false,
        );
        rethrow;
      }
    }
  }

  Future<void> initialize({
    required String url,
    Map<String, String>? headers,
    bool play = false,
  }) => open(url, headers: headers, play: play);

  void _updateAspect() {
    final w = _player?.state.width;
    final h = _player?.state.height;
    if (w != null && h != null && w > 0 && h > 0) {
      value = value.copyWith(aspectRatio: w / h, isInitialized: true);
    }
  }

  void _scheduleDurationRefresh(Player player) {
    void pick() {
      if (_disposed || _player != player) return;
      final d = player.state.duration;
      if (d > Duration.zero && d != value.duration) {
        value = value.copyWith(duration: d, isInitialized: true);
      }
      _updateAspect();
    }

    pick();
    for (final ms in const <int>[300, 800, 1500, 3000, 6000]) {
      Future<void>.delayed(Duration(milliseconds: ms), pick);
    }
  }

  Future<void> play() async {
    if (_disposed) return;
    await _player?.play();
  }

  Future<void> pause() async {
    if (_disposed) return;
    await _player?.pause();
  }

  Future<void> playOrPause() async {
    final p = _player;
    if (p == null || _disposed) return;
    if (p.state.playing) {
      await p.pause();
    } else {
      await p.play();
    }
  }

  Future<void> seekTo(Duration position) async {
    if (_disposed) return;
    await _player?.seek(position);
    value = value.copyWith(position: position);
  }

  Future<void> setPlaybackSpeed(double speed) async {
    if (_disposed) return;
    await _player?.setRate(speed);
    value = value.copyWith(playbackSpeed: speed);
  }

  Future<void> setLooping(bool looping) async {
    if (_disposed) return;
    await _player?.setPlaylistMode(
      looping ? PlaylistMode.single : PlaylistMode.none,
    );
  }

  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    // 兼容 0-1（UI）与 0-100（播放器）两种刻度
    final v = volume <= 1.0 ? (volume * 100.0) : volume;
    final clamped = v.clamp(0.0, 100.0).toDouble();
    try {
      await _player?.setVolume(clamped);
    } catch (_) {}
    value = value.copyWith(volume: clamped);
  }

  /// 渲染视频画面。
  Widget buildView({
    BoxFit fit = BoxFit.contain,
    double? aspectRatio,
    bool showBuffering = false,
  }) {
    var ratio = aspectRatio ?? value.aspectRatio;
    final validRatio = (ratio.isFinite && ratio > 0) ? ratio : null;
    final vc = _videoController;
    if (vc == null) {
      return AspectRatio(
        aspectRatio: validRatio ?? 16 / 9,
        child: const ColoredBox(color: Colors.black),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: Colors.black,
          child: Video(
            controller: vc,
            fit: fit,
            aspectRatio: validRatio,
            controls: NoVideoControls,
          ),
        ),
        if (showBuffering && value.isInitialized && value.isBuffering)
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

  Future<void> _disposePlayerOnly() async {
    for (final s in _subs) {
      try {
        await s.cancel();
      } catch (_) {}
    }
    _subs.clear();
    final p = _player;
    _player = null;
    _videoController = null;
    if (p != null) {
      try {
        await p.dispose();
      } catch (_) {}
    }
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
    await _disposePlayerOnly();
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

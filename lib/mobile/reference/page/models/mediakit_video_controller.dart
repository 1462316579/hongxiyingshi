import 'package:idsfun/mobile/core/app_log.dart';

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// 与页面自定义控件兼容的播放器状态。
///
/// 字段名保持与 video_player 的 VideoPlayerValue 一致，页面无需修改控件样式。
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
    );
  }
}

/// 使用 media_kit 作为播放内核的控制器。
///
/// 对外暴露与 video_player 控制器一致的方法，视频画面通过 [buildView] 返回，
/// 页面原有的自定义播放控件和布局保持不变。
class MediaKitVideoController extends ValueNotifier<PlayerValue> {
  MediaKitVideoController({
    bool tvMode = false,
    VideoControllerConfiguration? configuration,
  }) : super(const PlayerValue()) {
    _player = Player();
    _tvMode = tvMode;
    _configuration = configuration;
    // Linux 桌面上某些 libmpv 构建在创建 VideoOutput 时会触发 mpv 配置断言导致
    // 进程 abort（表现为点击视频后闪退）。延迟创建 VideoController 到首次 open/build。
    if (!Platform.isLinux) {
      _ensureVideoController();
    }
    _subscribe();
  }

  late final Player _player;
  VideoController? _videoController;
  bool _tvMode = false;
  VideoControllerConfiguration? _configuration;

  VideoController _ensureVideoController() {
    final existing = _videoController;
    if (existing != null) return existing;
    final configuration =
        _configuration ??
        (_tvMode
            ? const VideoControllerConfiguration(
                vo: 'mediacodec_embed',
                hwdec: 'auto-safe',
                enableHardwareAcceleration: true,
                androidAttachSurfaceAfterVideoParameters: false,
              )
            : const VideoControllerConfiguration(
                hwdec: 'auto-safe',
                enableHardwareAcceleration: true,
              ));
    final vc = VideoController(_player, configuration: configuration);
    _videoController = vc;
    return vc;
  }

  final List<StreamSubscription<dynamic>> _subscriptions = [];

  String _currentUrl = '';
  String? _lastError;
  bool _disposed = false;
  Future<void>? _disposeFuture;

  final StreamController<bool> _completedController =
      StreamController<bool>.broadcast();

  Stream<bool> get completedStream => _completedController.stream;
  Player get player => _player;
  VideoController get videoController => _ensureVideoController();

  void _subscribe() {
    _subscriptions.add(
      _player.stream.playing.listen((playing) {
        _update(isPlaying: playing);
      }),
    );
    _subscriptions.add(
      _player.stream.position.listen((position) {
        _update(position: position);
      }),
    );
    _subscriptions.add(
      _player.stream.duration.listen((duration) {
        _update(duration: duration);
      }),
    );
    _subscriptions.add(
      _player.stream.rate.listen((rate) {
        _update(playbackSpeed: rate);
      }),
    );
    _subscriptions.add(
      _player.stream.volume.listen((volume) {
        _update(volume: volume);
      }),
    );
    _subscriptions.add(
      _player.stream.buffering.listen((buffering) {
        _update(isBuffering: buffering);
      }),
    );
    _subscriptions.add(
      _player.stream.completed.listen((completed) {
        if (!_completedController.isClosed) {
          _completedController.add(completed);
        }
      }),
    );
    _subscriptions.add(
      _player.stream.videoParams.listen((params) {
        final w = params.dw ?? params.w ?? 0;
        final h = params.dh ?? params.h ?? 0;
        if (w > 0 && h > 0) {
          _update(aspectRatio: w / h);
        }
      }),
    );
    _subscriptions.add(
      _player.stream.error.listen((error) {
        // libmpv 可能在播放过程中抛出非致命的解码器/日志错误，不能因此让正在
        // 正常播放的视频进入死循环重试。初始化阶段没有视频轨时才视为致命错误。
        _lastError ??= error;
        if (value.isInitialized && _hasUsableMediaTrack()) return;
        _update(hasError: true, errorDescription: error, isPlaying: false);
      }),
    );
  }

  bool _hasUsableMediaTrack() {
    final state = _player.state;
    final params = state.videoParams;
    final w = params.dw ?? params.w ?? 0;
    final h = params.dh ?? params.h ?? 0;
    if ((w > 0 && h > 0) || state.duration > Duration.zero) return true;
    return state.tracks.video.any(
      (track) => track.id != 'auto' && track.id != 'no',
    );
  }

  void _update({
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
  }) {
    if (_disposed) return;
    value = value.copyWith(
      isInitialized: isInitialized,
      position: position,
      duration: duration,
      isPlaying: isPlaying,
      hasError: hasError,
      errorDescription: errorDescription,
      clearErrorDescription: clearErrorDescription,
      aspectRatio: aspectRatio,
      playbackSpeed: playbackSpeed,
      volume: volume,
      isBuffering: isBuffering,
    );
  }

  Future<void> _setNativeProperty(
    NativePlayer player,
    String property,
    String value,
  ) async {
    try {
      await player
          .setProperty(property, value)
          .timeout(const Duration(seconds: 3));
    } catch (e) {
      appLog('media_kit 设置 $property=$value 失败: $e');
    }
  }

  /// 调整 libmpv/FFmpeg 的探测行为，提升无扩展名或非常规封装的识别率。
  Future<void> _applyDemuxerOptions({String? forcedFormat}) async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;

    // 仅在移动端设置 demuxer 探测参数。桌面端 media_kit/libmpv 的内置 FFmpeg
    // 版本/选项组合在某些环境会触发 mpv 配置断言导致进程直接 abort（闪退）。
    final isMobile = Platform.isAndroid || Platform.isIOS;
    if (!isMobile) {
      if (_currentUrl.toLowerCase().startsWith('rtsp://')) {
        await _setNativeProperty(platform, 'rtsp-transport', 'udp');
      }
      return;
    }

    // 降低 libavformat 的探测分数，避免 CDN 直链缺少扩展名时直接放弃。
    await _setNativeProperty(platform, 'demuxer-lavf-probescore', '10');

    // FFmpeg 7 默认按后缀白名单校验 hls 的子播放列表和分片。解析接口返回的
    // m3u8 常见形如 /play/ts/<hash>?token=... 的分片，没有 .ts 后缀，会被
    // 直接拒绝并提示无法识别格式；放开后缀校验后才能正常起播。
    await _setNativeProperty(
      platform,
      'demuxer-lavf-o',
      'extension_picky=0,allowed_extensions=ALL,allowed_segment_extensions=ALL',
    );

    // 仅在页面明确给出格式时强制 demuxer，避免把正常流误判成错误格式。
    if (forcedFormat != null && forcedFormat.isNotEmpty) {
      await _setNativeProperty(platform, 'demuxer-lavf-format', forcedFormat);
    }

    if (_currentUrl.toLowerCase().startsWith('rtsp://')) {
      await _setNativeProperty(platform, 'rtsp-transport', 'udp');
    }
  }

  /// 打开媒体地址。[headers] 用于需要 Referer / UA 的源站。
  ///
  /// [forcedFormat] 是 libavformat 的 demuxer 名称（mp4/mpegts/flv/hls 等），
  /// 仅用于普通探测失败后的兜底尝试。
  Future<void> open(
    String url, {
    Map<String, String>? headers,
    String? forcedFormat,
    bool play = false,
  }) async {
    if (_disposed) return;
    _currentUrl = url;
    _lastError = null;
    final previousVolume = value.volume;
    value = PlayerValue(volume: previousVolume);

    await _applyDemuxerOptions(forcedFormat: forcedFormat);

    // Always pass headers explicitly (even an empty map). Media(url) reuses
    // cached headers from a previous open of the same URI, which breaks the
    // "fallback without Referer" candidates in the page layer.
    final media = Media(url, httpHeaders: headers ?? const <String, String>{});

    try {
      await _player
          .open(media, play: play)
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw Exception('打开媒体超时 ($_currentUrl)');
    }

    // 与 video_player.initialize() 行为对齐：等待拿到时长或视频轨后再认为初始化完成。
    // media_kit 的错误通过 stream 异步回调，这里一并捕获。HLS/慢源给更长探测时间。
    for (var i = 0; i < 120; i++) {
      if (_disposed) return;
      if (_lastError != null && !_hasUsableMediaTrack()) {
        throw Exception('$_lastError ($_currentUrl)');
      }
      if (_hasUsableMediaTrack()) break;
      await Future.delayed(const Duration(milliseconds: 100));
    }

    if (!_hasUsableMediaTrack()) {
      // 最后再给一次机会：无致命错误时尝试以当前状态初始化，避免误判。
      if (_lastError == null) {
        final state = _player.state;
        final params = state.videoParams;
        final w = params.dw ?? params.w ?? 0;
        final h = params.dh ?? params.h ?? 0;
        value = PlayerValue(
          isInitialized: true,
          duration: state.duration,
          position: state.position,
          isPlaying: state.playing,
          aspectRatio: w > 0 && h > 0 ? w / h : 16 / 9,
          playbackSpeed: state.rate,
          volume: state.volume,
          isBuffering: state.buffering,
        );
        return;
      }
      final error = _lastError ?? '媒体无有效视频轨道或时长';
      throw Exception('$error ($_currentUrl)');
    }

    // 非致命错误不应保留在对外状态里。
    _lastError = null;
    final state = _player.state;
    final params = state.videoParams;
    final w = params.dw ?? params.w ?? 0;
    final h = params.h ?? params.h ?? 0;
    value = PlayerValue(
      isInitialized: true,
      duration: state.duration,
      position: state.position,
      isPlaying: state.playing,
      aspectRatio: w > 0 && h > 0 ? w / h : 16 / 9,
      playbackSpeed: state.rate,
      volume: state.volume,
      isBuffering: state.buffering,
    );
  }

  Future<void> play() async {
    if (!value.isInitialized || _disposed) return;
    await _player.play();
  }

  Future<void> pause() async {
    if (!value.isInitialized || _disposed) return;
    await _player.pause();
  }

  Future<void> playOrPause() async {
    if (_disposed) return;
    await _player.playOrPause();
  }

  Future<void> seekTo(Duration position) async {
    if (!value.isInitialized || _disposed) return;
    await _player.seek(position);
    _update(position: position);
  }

  Future<void> setPlaybackSpeed(double speed) async {
    if (!value.isInitialized || _disposed) return;
    await _player.setRate(speed);
    _update(playbackSpeed: speed);
  }

  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    final clamped = volume.clamp(0, 100).toDouble();
    await _player.setVolume(clamped);
    _update(volume: clamped);
  }

  /// 渲染视频画面。样式与原来的 Chewie(showControls: false) 保持一致：
  /// 黑色填充、无内置控制条、由页面自定义控件覆盖。
  Widget buildView({BoxFit fit = BoxFit.contain, double? aspectRatio}) {
    var ratio = aspectRatio ?? value.aspectRatio;
    if (!ratio.isFinite || ratio <= 0) ratio = 16 / 9;
    final vc = _ensureVideoController();
    return Video(
      controller: vc,
      controls: NoVideoControls,
      fit: fit,
      aspectRatio: ratio,
      fill: const Color(0xFF000000),
      wakelock: false,
    );
  }

  /// 安全释放。媒体打开失败时 libmpv 可能仍在后台线程里挣扎，直接同步
  /// dispose 有概率阻塞 Android 主线程，所以先 stop、短暂等待，再销毁。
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

    final cancellations = _subscriptions.map((s) => s.cancel()).toList();
    _subscriptions.clear();
    await Future.wait(cancellations, eagerError: false);
    if (!_completedController.isClosed) {
      await _completedController.close();
    }

    try {
      await _player.stop().timeout(const Duration(milliseconds: 300));
    } catch (_) {}
    await Future.delayed(const Duration(milliseconds: 200));

    try {
      await _player.dispose().timeout(const Duration(seconds: 3));
    } catch (e) {
      appLog('释放 media_kit Player 失败: $e');
    }
    super.dispose();
  }

  @override
  void dispose() {
    unawaited(disposeSafely());
    super.dispose();
  }

  String get currentUrl => _currentUrl;
}

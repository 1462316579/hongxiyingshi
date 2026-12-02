import 'dart:async';
import 'dart:io';

import 'package:castscreen/castscreen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 播放器系统能力统一入口。
///
/// Android 走 MainActivity 的原生 PiP；iOS 通过原生 AVPlayerLayer +
/// AVPictureInPictureController 实现真正的系统画中画，不再因 media_kit
/// 渲染层限制而直接返回“不支持”。
class MediaControlService {
  static const MethodChannel _pipChannel = MethodChannel('idsfun/media');

  static final StreamController<bool> _pipStateController =
      StreamController<bool>.broadcast();
  static bool _pipHandlerRegistered = false;

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get isIOS => !kIsWeb && Platform.isIOS;

  /// 画中画进入/退出事件。Android 来自 Activity 生命周期回调，iOS 来自原生 PiP delegate。
  static Stream<bool> get pipStateChanges {
    _ensurePipHandler();
    return _pipStateController.stream;
  }

  static void _ensurePipHandler() {
    if (_pipHandlerRegistered) return;
    _pipHandlerRegistered = true;
    _pipChannel.setMethodCallHandler((call) async {
      if (call.method != 'pipStateChanged') return;
      final arguments = call.arguments;
      final inPip = arguments is Map
          ? arguments['inPip'] == true
          : arguments == true;
      if (!_pipStateController.isClosed) _pipStateController.add(inPip);
    });
  }

  static Future<bool> supportsPictureInPicture() async {
    if (!isAndroid && !isIOS) return false;
    try {
      return await _pipChannel.invokeMethod<bool>('supportsPip') ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// 进入系统画中画。
  ///
  /// [url]/[headers]/[position] 只在 iOS 使用：原生会临时用 AVPlayer 播放同一地址，
  /// 退出后由调用方把进度同步回 media_kit，避免双路声音和黑屏。
  /// [aspectRatio]/[sourceRect] 只在 Android 使用，用于避免 PiP 窗口上下黑边。
  static Future<bool> enterPictureInPicture({
    String? url,
    Map<String, String>? headers,
    Duration position = Duration.zero,
    double? aspectRatio,
    List<num>? sourceRect,
    double? speed,
  }) async {
    _ensurePipHandler();
    final arguments = <String, dynamic>{
      'aspectRatio': ?aspectRatio,
      'sourceRect': ?sourceRect,
    };

    if (isIOS) {
      if (url == null || url.trim().isEmpty) {
        throw PlatformException(
          code: 'PIP_NO_URL',
          message: '当前没有可画中画播放的地址',
        );
      }
      arguments
        ..['url'] = url
        ..['headers'] = headers ?? const <String, String>{}
        ..['positionMs'] = position.inMilliseconds
        ..['speed'] = speed ?? 1.0;
    }

    final entered = await _pipChannel.invokeMethod<bool>('enterPip', arguments) ??
        false;
    if (!entered) {
      throw PlatformException(
        code: 'PIP_UNAVAILABLE',
        message: '设备或系统不支持画中画',
      );
    }
    return true;
  }

  /// iOS 原生 PiP 播放器当前进度；其他平台返回零。
  static Future<Duration> currentPictureInPicturePosition() async {
    if (!isIOS) return Duration.zero;
    try {
      final ms = await _pipChannel.invokeMethod<num>('getPipPosition') ?? 0;
      return Duration(milliseconds: ms.toInt());
    } catch (_) {
      return Duration.zero;
    }
  }

  /// 主动退出画中画。Android 由系统手势控制，这里保持兼容口。
  static Future<void> exitPictureInPicture() async {
    try {
      await _pipChannel.invokeMethod<bool>('exitPip');
    } catch (_) {}
  }

  /// 把当前播放地址推送到 DLNA 设备。换集时复用同一设备即可继续投屏。
  static Future<void> castToDevice(Device device, String url) async {
    final service = device.avTransportService;
    if (_isBlank(url)) {
      throw StateError('当前无可用视频地址');
    }
    if (service == null) {
      throw UnsupportedError('该设备不支持投屏');
    }
    await service.invokeMap('SetAVTransportURI', {
      'CurrentURI': url,
      'CurrentURIMetaData': '',
    });
    await service.invokeMap('Play', {'Speed': '1'});
  }

  /// 停止投屏并释放设备侧播放状态。
  static Future<void> stopCasting(Device device) async {
    final service = device.avTransportService;
    if (service == null) return;
    await service.invokeMap('Stop', <String, String>{});
  }

  static bool _isBlank(String value) => value.trim().isEmpty;
}

import 'dart:io';

import 'package:castscreen/castscreen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android 系统画中画与 DLNA 投屏能力。
class MediaControlService {
  const MediaControlService._();

  static const MethodChannel _channel = MethodChannel('idsfun/media');

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;

  static Future<bool> supportsPictureInPicture() async {
    if (!isAndroid && !Platform.isIOS) return false;
    try {
      return await _channel.invokeMethod<bool>('supportsPip') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> enterPictureInPicture({
    String? url,
    Map<String, String>? headers,
    Duration position = Duration.zero,
    required double aspectRatio,
    List<num>? sourceRect,
    double? speed,
  }) async {
    if (!isAndroid && !Platform.isIOS) return false;
    try {
      return await _channel.invokeMethod<bool>('enterPip', {
            'aspectRatio': aspectRatio,
            'sourceRect': ?sourceRect,
            if (Platform.isIOS) ...{
              'url': url,
              'headers': headers ?? const <String, String>{},
              'positionMs': position.inMilliseconds,
              'speed': speed ?? 1.0,
            },
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  static Future<List<Device>> discoverCastDevices() async {
    if (!isAndroid) return const [];
    try {
      await _channel.invokeMethod<bool>('acquireMulticastLock');
      return await CastScreen.discoverDevice(
        timeout: const Duration(seconds: 4),
      );
    } finally {
      try {
        await _channel.invokeMethod<bool>('releaseMulticastLock');
      } catch (_) {}
    }
  }

  static Future<void> castToDevice(Device device, String url) async {
    if (url.trim().isEmpty) throw StateError('当前无可用视频地址');
    final service = device.avTransportService;
    if (service == null) throw UnsupportedError('该设备不支持视频投屏');
    await service.invokeMap('SetAVTransportURI', {
      'CurrentURI': url,
      'CurrentURIMetaData': '',
    });
    await service.invokeMap('Play', {'Speed': '1'});
  }

  static Future<void> stopCasting(Device device) async {
    final service = device.avTransportService;
    if (service == null) return;
    await service.invokeMap('Stop', const <String, String>{});
  }
}

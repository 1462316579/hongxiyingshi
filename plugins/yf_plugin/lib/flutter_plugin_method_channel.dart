import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'flutter_plugin_platform_interface.dart';

/// An implementation of [FlutterPluginPlatform] that uses method channels.
class MethodChannelFlutterPlugin extends FlutterPluginPlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('yf_plugin');

  @override
  Future<String?> getPlatformVersion() async {
    final version = await methodChannel.invokeMethod<String>(
      'getPlatformVersion',
    );
    return version;
  }

  @override
  Future<String?> reward(String adId) async {
    final reward = await methodChannel.invokeMethod<String>('reward', {
      "adId": adId,
    });
    return reward;
  }

  @override
  Future<String?> rewardWithExtra(
    String adId,
    Map<String, String> extra,
  ) async {
    final reward = await methodChannel.invokeMethod<String>('reward', {
      "adId": adId,
      "extra": extra,
    });
    return reward;
  }

  @override
  Future<String?> unifiedInterstitialAd(String adId) async {
    final unifiedInterstitialAd = await methodChannel.invokeMethod<String>(
      'interstitial',
      {"adId": adId},
    );

    return unifiedInterstitialAd;
  }

  @override
  Future<bool?> initSdk(
    String appId, {
    Duration? timeout,
    bool? noFillBackoff,
  }) async {
    // 不传可选参数时只带 appId，与原来完全一样
    final args = <String, dynamic>{"appId": appId};
    if (timeout != null) {
      args["timeoutMillis"] = timeout.inMilliseconds;
    }
    // 传了才带（true、false 都照传）；不传时由库决定（1.2.2 起默认开启）
    if (noFillBackoff != null) {
      args["noFillBackoff"] = noFillBackoff;
    }
    final initSdk = await methodChannel.invokeMethod<bool>('init', args);
    return initSdk;
  }
}

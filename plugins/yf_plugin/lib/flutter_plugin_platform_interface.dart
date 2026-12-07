import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'flutter_plugin_method_channel.dart';

abstract class FlutterPluginPlatform extends PlatformInterface {
  /// Constructs a FlutterPluginPlatform.
  FlutterPluginPlatform() : super(token: _token);

  static final Object _token = Object();

  static FlutterPluginPlatform _instance = MethodChannelFlutterPlugin();

  /// The default instance of [FlutterPluginPlatform] to use.
  ///
  /// Defaults to [MethodChannelFlutterPlugin].
  static FlutterPluginPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [FlutterPluginPlatform] when
  /// they register themselves.
  static set instance(FlutterPluginPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }

  Future<String?> reward(String adId) {
    throw UnimplementedError('reward() has not been implemented.');
  }

  Future<String?> rewardWithExtra(String adId, Map<String, String> extra) {
    throw UnimplementedError('reward() has not been implemented.');
  }

  Future<String?> unifiedInterstitialAd(String adId) {
    throw UnimplementedError(
      'unifiedInterstitialAd() has not been implemented.',
    );
  }

  Future<bool?> initSdk(
    String appId, {
    Duration? timeout,
    bool? noFillBackoff,
  }) {
    throw UnimplementedError('initSdk() has not been implemented.');
  }
}

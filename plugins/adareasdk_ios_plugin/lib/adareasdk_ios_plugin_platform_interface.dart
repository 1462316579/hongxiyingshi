import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'adareasdk_ios_plugin_method_channel.dart';

abstract class AdareasdkIosPluginPlatform extends PlatformInterface {
  /// Constructs a AdareasdkIosPluginPlatform.
  AdareasdkIosPluginPlatform() : super(token: _token);

  static final Object _token = Object();

  static AdareasdkIosPluginPlatform _instance =
      MethodChannelAdareasdkIosPlugin();

  /// The default instance of [AdareasdkIosPluginPlatform] to use.
  ///
  /// Defaults to [MethodChannelAdareasdkIosPlugin].
  static AdareasdkIosPluginPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [AdareasdkIosPluginPlatform] when
  /// they register themselves.
  static set instance(AdareasdkIosPluginPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }
}

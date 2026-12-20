import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'adareasdk_ios_plugin_platform_interface.dart';

/// An implementation of [AdareasdkIosPluginPlatform] that uses method channels.
class MethodChannelAdareasdkIosPlugin extends AdareasdkIosPluginPlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('adareasdk_ios_plugin');

  @override
  Future<String?> getPlatformVersion() async {
    final version = await methodChannel.invokeMethod<String>(
      'getPlatformVersion',
    );
    return version;
  }
}

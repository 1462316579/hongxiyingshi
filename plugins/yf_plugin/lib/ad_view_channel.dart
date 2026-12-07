import 'package:flutter/services.dart';

/// 一个广告视图的独立通道。
///
/// 在创建 AndroidView 之前注册：原生视图在构造期间就可能同步发事件（onLoaded，或前置检查、
/// 上游未就绪时的 onError），那时 Dart 还拿不到 Flutter 分配的视图编号，所以编号由这里生成，
/// 经创建参数的 channelId 交给原生（原生侧按同样的规则起通道名）。
class AdViewChannel {
  static int _seq = 0;

  /// 递增的编号，从 1 起。
  final int id;

  /// 通道名：'<viewType>/<id>'。
  final String name;

  final MethodChannel _channel;

  AdViewChannel._(this.id, this.name) : _channel = MethodChannel(name);

  factory AdViewChannel(
    String viewType,
    Future<dynamic> Function(MethodCall call) handler,
  ) {
    final id = ++_seq;
    final c = AdViewChannel._(id, '$viewType/$id');
    c._channel.setMethodCallHandler(handler);
    return c;
  }

  /// 创建参数：在 base 的基础上加上 channelId。
  Map<String, dynamic> params(Map<String, dynamic> base) => {
        ...base,
        'channelId': id,
      };

  /// 撤掉处理函数，之后这个通道上的事件都被丢弃。
  void dispose() => _channel.setMethodCallHandler(null);
}

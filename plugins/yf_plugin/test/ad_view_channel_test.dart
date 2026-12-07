import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yf_plugin/ad_view_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const codec = StandardMethodCodec();

  // 模拟原生侧在某个通道上发来一个事件
  Future<void> send(String channel, String method) async {
    await messenger.handlePlatformMessage(
      channel,
      codec.encodeMethodCall(MethodCall(method, '')),
      (_) {},
    );
  }

  test('两个视图拿到不同的通道名', () {
    final a = AdViewChannel('t', (_) async {});
    final b = AdViewChannel('t', (_) async {});
    expect(a.name, isNot(b.name));
    expect(a.name, startsWith('t/'));
    a.dispose();
    b.dispose();
  });

  test('创建参数带上编号', () {
    final a = AdViewChannel('t', (_) async {});
    expect(a.params({'adId': 'x'}), {'adId': 'x', 'channelId': a.id});
    a.dispose();
  });

  test('事件只到自己的处理函数', () async {
    final seenA = <String>[];
    final seenB = <String>[];
    final a = AdViewChannel('t', (c) async => seenA.add(c.method));
    final b = AdViewChannel('t', (c) async => seenB.add(c.method));
    await send(a.name, 'onExposure');
    expect(seenA, ['onExposure']);
    expect(seenB, isEmpty);
    a.dispose();
    b.dispose();
  });

  test('dispose之后不再收到', () async {
    final seen = <String>[];
    final a = AdViewChannel('t', (c) async => seen.add(c.method));
    a.dispose();
    await send(a.name, 'onExposure');
    expect(seen, isEmpty);
  });
}

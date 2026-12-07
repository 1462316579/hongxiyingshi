import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yf_plugin/flutter_plugin_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final platform = MethodChannelFlutterPlugin();
  const channel = MethodChannel('yf_plugin');
  late MethodCall last;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          last = call;
          return true;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('不传选项_参数里只有应用编号', () async {
    expect(await platform.initSdk('333725'), true);
    expect(last.method, 'init');
    expect(last.arguments, {'appId': '333725'});
  });

  test('传超时_换算成毫秒', () async {
    await platform.initSdk('333725', timeout: const Duration(seconds: 3));
    expect(last.arguments, {'appId': '333725', 'timeoutMillis': 3000});
  });

  test('打开退避', () async {
    await platform.initSdk('333725', noFillBackoff: true);
    expect(last.arguments, {'appId': '333725', 'noFillBackoff': true});
  });

  test('显式关闭退避_照传false', () async {
    // 库 1.2.2 起默认开退避，传 false 必须送到原生侧才关得掉
    await platform.initSdk('333725', noFillBackoff: false);
    expect(last.arguments, {'appId': '333725', 'noFillBackoff': false});
  });
}

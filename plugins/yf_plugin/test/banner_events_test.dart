import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yf_plugin/banner/banner.dart';
import 'package:yf_plugin/callback/ad_callback.dart';

void main() {
  // 不在安卓平台上，组件不创建 AndroidView，但 initState 里照样注册自己的通道；这里只测事件分发。
  testWidgets('横幅收到onLoaded_回调onLoad', (tester) async {
    var loaded = 0;
    await tester.pumpWidget(
      BannerView(
        viewWidth: 320,
        viewHeight: 50,
        adId: 'a',
        callBack: YFBannerCallBack(onLoad: () => loaded++),
      ),
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    const codec = StandardMethodCodec();
    // 编号由 AdViewChannel 递增生成；这个文件里只建了一个横幅，逐个试，只有它自己的通道会处理
    for (var i = 1; i <= 20; i++) {
      await messenger.handlePlatformMessage(
        'com.yufeng.flutter_plugin/BannerAdView/$i',
        codec.encodeMethodCall(const MethodCall('onLoaded', '')),
        (_) {},
      );
    }
    expect(loaded, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}

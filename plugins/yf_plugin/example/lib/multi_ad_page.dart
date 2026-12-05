import 'package:flutter/material.dart';

import 'package:yf_plugin/callback/ad_callback.dart';
import 'package:yf_plugin/yf_plugin.dart';

/// 同一页放两个横幅、两个信息流（插件 1.2.0 起每个广告视图有自己的通道，事件只到自己）。
/// 用 SingleChildScrollView 而不是 ListView：四个视图要在页面打开时一起创建。
class MultiAdPage extends StatefulWidget {
  const MultiAdPage({Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() => _MultiAdPageState();
}

class _MultiAdPageState extends State<MultiAdPage> {
  @override
  void initState() {
    super.initState();
    debugPrint('多个广告：页面打开');
  }

  @override
  void dispose() {
    debugPrint('多个广告：页面关闭');
    super.dispose();
  }

  Widget _banner(int n) {
    return YFPlugin().bannerView(
      viewWidth: 640,
      viewHeight: 100,
      adId: "ECkQ22UN",
      callBack: YFBannerCallBack(
        onLoad: () => debugPrint('第$n个横幅 onLoad'),
        onExposure: () => debugPrint('第$n个横幅 onExposure'),
        onError: (code, message) => debugPrint('第$n个横幅 onError $code $message'),
        onClick: () => debugPrint('第$n个横幅 onClick'),
        onClose: () => debugPrint('第$n个横幅 onClose'),
      ),
    );
  }

  Widget _native(int n) {
    return YFPlugin().nativeAdVIew(
      viewWidth: 400,
      viewHeight: 300,
      adId: "00PL2k9m",
      callBack: YFExpressCallBack(
        onLoad: () => debugPrint('第$n个信息流 onLoad'),
        onExposure: () => debugPrint('第$n个信息流 onExposure'),
        onError: (code, message) =>
            debugPrint('第$n个信息流 onError $code $message'),
        onClick: () => debugPrint('第$n个信息流 onClick'),
        onClose: () => debugPrint('第$n个信息流 onClose'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('多个广告')),
      body: SingleChildScrollView(
        child: Column(
          children: [_banner(1), _native(1), _banner(2), _native(2)],
        ),
      ),
    );
  }
}

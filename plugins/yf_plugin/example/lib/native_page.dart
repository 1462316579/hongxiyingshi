import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:yf_plugin/callback/ad_callback.dart';
import 'package:yf_plugin/yf_plugin.dart';

class NativePage extends StatefulWidget {
  const NativePage({Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() => _NativePageState();
}

class _NativePageState extends State<NativePage> {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text("信息流")),
        body: Column(
          children: [
            YFPlugin().nativeAdVIew(
              viewWidth: 400,
              viewHeight: 300,
              adId: "00PL2k9m",
              callBack: YFExpressCallBack(
                onExposure: () {
                  print("信息流广告显示");
                },
                onError: (code, msg) {
                  print("信息流广告错误 $code $msg");
                },
                onClick: () {
                  print("信息流广告被点击");
                },
                onClose: () {
                  print("信息流广告关闭");
                },
                onLoad: () {
                  print("信息流广告加载");
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

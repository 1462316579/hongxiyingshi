import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:yf_plugin/callback/ad_callback.dart';
import 'package:yf_plugin/yf_plugin.dart';

class NativeUnifiedPage extends StatefulWidget {
  const NativeUnifiedPage({Key? key}) : super(key: key);

  @override
  State<StatefulWidget> createState() => _NativePageState();
}

class _NativePageState extends State<NativeUnifiedPage> {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text("贴片")),
        body: Container(
          color: Colors.cyanAccent,
          width: 600,
          height: 400,
          child: YFPlugin().nativeUnifiedAdVIew(
            viewWidth: 400,
            viewHeight: 300,
            adId: "0HH2sO9S",
            callBack: YFExpressCallBack(
              onExposure: () {
                print("贴片广告显示");
              },
              onError: (code, msg) {
                print("贴片错误 $code $msg");
              },
              onClick: () {
                print("贴片广告被点击");
              },
              onClose: () {
                print("贴片广告关闭");
              },
              onLoad: () {
                print("贴片广告加载");
              },
            ),
          ),
        ),
      ),
    );
  }
}

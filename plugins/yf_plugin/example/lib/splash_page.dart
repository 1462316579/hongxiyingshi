import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:yf_plugin/callback/ad_callback.dart';
import 'package:yf_plugin/yf_plugin.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({Key? key}) : super(key: key);

  @override
  _SplashPageState createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  var _inited;

  @override
  void initState() {
    // TODO: implement initState
    super.initState();
    _inited = true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _inited
          ? Container(
              child: YFPlugin().splashAdView(
                adId: "pNQOqsjM",
                callBack: YFSplashCallBack(
                  onExposure: () {
                    print("开屏广告显示");
                  },
                  onClick: () {
                    print("开屏广告点击");
                  },
                  onClose: () {
                    print("开屏广告关闭");
                    Navigator.pop(context);
                  },
                  onError: (code, message) {
                    print("开屏广告失败  $code $message");
                    Navigator.pop(context);
                  },
                  onLoad: () {
                    print("开屏广告已加载");
                  },
                ),
              ),
            )
          : Container(),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:yf_plugin/callback/ad_callback.dart';
import 'package:yf_plugin/yf_plugin.dart';

class BannerPage extends StatefulWidget {
  const BannerPage({Key? key}) : super(key: key);

  @override
  _BannerPageState createState() => _BannerPageState();
}

class _BannerPageState extends State<BannerPage> {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text("Banner广告")),
        body: Column(
          children: [
            YFPlugin().bannerView(
              //广告宽 单位dp
              viewWidth: 640,
              //广告高  单位dp   宽高比应该为6.4:1
              viewHeight: 100,
              adId: "ECkQ22UN",
              // 广告回调
              callBack: YFBannerCallBack(
                onExposure: () {
                  print("Banner广告显示");
                },
                onError: (code, message) {
                  print("Banner广告错误 $code $message");
                },
                onClose: () {
                  print("Banner广告关闭");
                },
                onClick: () {
                  print("Banner广告点击");
                },
                onLoad: () {
                  print("banner读取");
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

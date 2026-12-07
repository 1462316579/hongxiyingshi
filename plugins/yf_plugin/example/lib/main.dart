import 'package:flutter/material.dart';

import 'dart:async';

import 'package:flutter/services.dart';

import 'package:flutter_plugin_example/banner_page.dart';
import 'package:flutter_plugin_example/multi_ad_page.dart';
import 'package:flutter_plugin_example/native_page.dart';
import 'package:flutter_plugin_example/native_unified.dart';
import 'package:flutter_plugin_example/splash_page.dart';
import 'package:yf_plugin/callback/ad_callback.dart';
import 'package:yf_plugin/callback/flutter_ad_stream.dart';
import 'package:yf_plugin/yf_plugin.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(home: const HomePage());
  }
}

class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);

  @override
  _MyAppState createState() => _MyAppState();
}

class _MyAppState extends State<HomePage> {
  String _platformVersion = 'Unknown';

  StreamSubscription? _adViewStream;
  final _flutterPlugin = YFPlugin();

  @override
  void initState() {
    super.initState();
    _adViewStream = FlutterAdStream.initAdStream(
      flutterRewardCallback: YFRewardCallBack(
        onLoad: () {
          print("激励广告读取");
        },
        onExposure: () {
          print("激励广告展示");
        },
        onClick: () {
          print("激励广告点击");
        },
        onClose: () {
          print("激励广告关闭");
        },
        onError: (code, message) {
          print("激励广告错误，code:$code,msg:$message");
        },
        onVideoComplete: () {
          print("激励播放完成");
        },
        onReward: () {
          print("激励回调");
        },
      ),
      interstitialCallBack: YFInterstitialCallBack(
        onLoad: () {
          print("插屏广告读取");
        },
        onClick: () {
          print("插屏广告点击");
        },
        onClose: () {
          print("插屏广告关闭");
        },
        onError: (code, msg) {
          print("插屏广告错误");
        },
        onExposure: () {
          print("插屏广告展示");
        },
      ),
    );
    initPlatformState();
  }

  // Platform messages are asynchronous, so we initialize in an async method.
  Future<void> initPlatformState() async {
    String platformVersion;

    // Platform messages may fail, so we use a try/catch PlatformException.
    // We also handle the message potentially returning null.
    try {
      platformVersion =
          await _flutterPlugin.getPlatformVersion() ??
          'Unknown platform version';
    } on PlatformException {
      platformVersion = 'Failed to get platform version.';
    }

    // If the widget was removed from the tree while the asynchronous platform
    // message was in flight, we want to discard the reply rather than calling
    // setState to update our non-existent appearance.
    if (!mounted) return;

    setState(() {
      _platformVersion = platformVersion;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Plugin example app')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              /*Container(
                  child: const AndroidView(viewType: "platform_viewgroup"),
                  color: Colors.black,
                  height: 200.0),*/
              MaterialButton(
                onPressed: () {
                  _flutterPlugin
                      .initSdk("333857")
                      .then((value) => print(value));
                  /*AdPlus.initSdk("1814134505018232833")
                      .then((value) => print(value))
                      .catchError((error) => print(error))
                      .whenComplete(() => print("Future代码结束"));*/
                },
                child: const Text('初始化sdk'),
                color: Colors.blue,
                padding: const EdgeInsets.only(left: 10.0, right: 10.0),
              ),
              MaterialButton(
                onPressed: () async {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) {
                        return const SplashPage();
                      },
                    ),
                  );
                },
                child: const Text('开屏广告'),
                color: Colors.blue,
                padding: const EdgeInsets.only(left: 10.0, right: 10.0),
              ),
              MaterialButton(
                onPressed: () async {
                  _flutterPlugin
                      .rewardWithExtra("aMHOLLrZ", {
                        "key1": "value1",
                        "key2": "value2",
                      })
                      .then((value) => print(value));
                },
                child: const Text('激励广告(服务器验证示例)'),
                color: Colors.blue,
                padding: const EdgeInsets.only(left: 10.0, right: 10.0),
              ),
              MaterialButton(
                onPressed: () async {
                  await _flutterPlugin
                      .reward("aMHOLLrZ")
                      .then((value) => print(value));
                },
                child: const Text('激励广告'),
                color: Colors.blue,
                padding: const EdgeInsets.only(left: 10.0, right: 10.0),
              ),
              MaterialButton(
                onPressed: () {
                  _flutterPlugin.unifiedInterstitialAd("j01EFi90");
                },
                child: const Text('插屏广告（半屏）'),
                color: Colors.blue,
                padding: const EdgeInsets.only(left: 10.0, right: 10.0),
              ),
              MaterialButton(
                onPressed: () {
                  _flutterPlugin.unifiedInterstitialAd("HLiEp291");
                },
                child: const Text('插屏广告（全屏）'),
                color: Colors.blue,
                padding: const EdgeInsets.only(left: 10.0, right: 10.0),
              ),
              MaterialButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) {
                        return const BannerPage();
                      },
                    ),
                  );
                },
                child: const Text('banner广告'),
                color: Colors.blue,
                padding: const EdgeInsets.only(left: 10.0, right: 10.0),
              ),
              MaterialButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) {
                        return const NativePage();
                      },
                    ),
                  );
                },
                child: const Text('信息流广告'),
                color: Colors.blue,
                padding: const EdgeInsets.only(left: 10.0, right: 10.0),
              ),
              MaterialButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) {
                        return const NativeUnifiedPage();
                      },
                    ),
                  );
                },
                child: const Text('贴片广告'),
                color: Colors.blue,
                padding: const EdgeInsets.only(left: 10.0, right: 10.0),
              ),
              MaterialButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) {
                        return const MultiAdPage();
                      },
                    ),
                  );
                },
                child: const Text('多个广告'),
                color: Colors.blue,
                padding: const EdgeInsets.only(left: 10.0, right: 10.0),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ads_plugin/flutter_ads_plugin.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _flutterAdsPlugin = FlutterAdsPlugin();

  late MethodChannel _feedAdChannel;
  late MethodChannel _bannerAdChannel;

  @override
  void initState() {
    super.initState();
    initAd();
    feedviewCallback();
    bannerviewCallback();
  }

  //feedview回调
  Future<void> feedviewCallback() async {
    _feedAdChannel = MethodChannel('flutter_ads_plugin/feedview_callback');
    _feedAdChannel.setMethodCallHandler((MethodCall call) async {
      switch (call.method) {
        case 'onError':
          String msg = call.arguments['msg'];
          _flutterAdsPlugin.logd("feedview_callback_onError: $msg");
          break;
        case 'onFeedAdLoad':
          _flutterAdsPlugin.logd("feedview_callback_onFeedAdLoad");
          break;
        case 'onADExposed':
          _flutterAdsPlugin.logd("feedview_callback_onADExposed");
          break;
        case 'onADClicked':
          _flutterAdsPlugin.logd("feedview_callback_onADClicked");
          break;
        case 'onADRenderSuccess':
          _flutterAdsPlugin.logd("feedview_callback_onADRenderSuccess");
          break;
        case 'onADError':
          String msg = call.arguments['msg'];
          _flutterAdsPlugin.logd("feedview_callback_onADError: $msg");
          break;
      }
    });
    setState(() {});
  }

  //bannerview回调
  Future<void> bannerviewCallback() async {
    _bannerAdChannel = MethodChannel('flutter_ads_plugin/bannerview_callback');
    _bannerAdChannel.setMethodCallHandler((MethodCall call) async {
      switch (call.method) {
        case 'onAdLoadError':
          String msg = call.arguments['msg'];
          _flutterAdsPlugin.logd("bannerview_callback_onAdLoadError: $msg");
          break;
        case 'onAdLoadSuccess':
          _flutterAdsPlugin.logd("bannerview_callback_onAdLoadSuccess");
          break;
        case 'onAdShown':
          _flutterAdsPlugin.logd("bannerview_callback_onAdShown");
          break;
        case 'onAdClicked':
          _flutterAdsPlugin.logd("bannerview_callback_onAdClicked");
          break;
        case 'onAdClosed':
          _flutterAdsPlugin.logd("bannerview_callback_onAdClosed");
          break;
        case 'onAdAutoRefreshed':
          _flutterAdsPlugin.logd("bannerview_callback_onAdAutoRefreshed");
          break;
        case 'onAdAutoRefreshFail':
          _flutterAdsPlugin.logd("bannerview_callback_onAdAutoRefreshFail");
          break;
      }
    });
    setState(() {});
  }

  //初始化广告
  Future<void> initAd() async {
    _flutterAdsPlugin.logd("initAd");
    _flutterAdsPlugin.initAd('222700', 1);
    setState(() {});
  }

  //load开屏广告
  Future<void> loadSplash() async {
    _flutterAdsPlugin.logd("loadSplash");
    _flutterAdsPlugin.loadSplash(
      '8184694064941594',
      onSplashAdSuccessPresent: () {
        //开屏广告成功展示，媒体可在此记录曝光。
        _flutterAdsPlugin.logd("loadSplash_onSplashAdSuccessPresent");
      },
      onSplashAdSuccessLoad: (String placementId) {
        //开屏广告成功加载。参数说明：placementId（报错的广告位Id）。
        _flutterAdsPlugin.logd(
          "loadSplash_onSplashAdSuccessLoad=" + placementId,
        );
        //开屏广告成功加载回调中播放这条开屏广告
        showSplash();
      },
      onSplashAdFailToLoad: (String code, String msg, String placementId) {
        //开屏广告加载失败。参数说明：error（报错信息，具体可看其内部code和message）、placementId（报错的广告位Id）。
        _flutterAdsPlugin.logd(
          "loadSplash_onSplashAdFailToLoad=" +
              code +
              ":" +
              msg +
              ":" +
              placementId,
        );
      },
      onSplashAdClicked: () {
        //开屏广告被点击。
        _flutterAdsPlugin.logd("loadSplash_onSplashAdClicked");
      },
      onSplashClosed: () {
        //开屏广告关闭。
        _flutterAdsPlugin.logd("loadSplash_onSplashClosed");
      },
    );
    setState(() {});
  }

  //show开屏广告
  Future<void> showSplash() async {
    _flutterAdsPlugin.logd("showSplash");
    _flutterAdsPlugin.showSplash();
    setState(() {});
  }

  //loadAndShow开屏广告
  Future<void> loadAndShowSplash() async {
    _flutterAdsPlugin.logd("loadAndShowSplash");
    _flutterAdsPlugin.loadAndShowSplash(
      '8184694064941594',
      onSplashAdSuccessPresent: () {
        //开屏广告成功展示，媒体可在此记录曝光。
        _flutterAdsPlugin.logd("loadAndShowSplash_onSplashAdSuccessPresent");
      },
      onSplashAdSuccessLoad: (String placementId) {
        //开屏广告成功加载。参数说明：placementId（报错的广告位Id）。
        _flutterAdsPlugin.logd(
          "loadAndShowSplash_onSplashAdSuccessLoad=" + placementId,
        );
      },
      onSplashAdFailToLoad: (String code, String msg, String placementId) {
        //开屏广告加载失败。参数说明：error（报错信息，具体可看其内部code和message）、placementId（报错的广告位Id）。
        _flutterAdsPlugin.logd(
          "loadAndShowSplash_onSplashAdFailToLoad=" +
              code +
              ":" +
              msg +
              ":" +
              placementId,
        );
      },
      onSplashAdClicked: () {
        //开屏广告被点击。
        _flutterAdsPlugin.logd("loadAndShowSplash_onSplashAdClicked");
      },
      onSplashClosed: () {
        //开屏广告关闭。
        _flutterAdsPlugin.logd("loadAndShowSplash_onSplashClosed");
      },
    );
    setState(() {});
  }

  //load插屏广告
  Future<void> loadInterstitial() async {
    _flutterAdsPlugin.logd("loadInterstitial");
    _flutterAdsPlugin.loadInterstitial(
      '8586650432385914',
      onInterstitialAdLoadSuccess: (String placementId) {
        //广告成功加载。参数说明：placementId（广告位Id）。
        _flutterAdsPlugin.logd(
          "loadInterstitial_onInterstitialAdLoadSuccess=" + placementId,
        );
        //广告成功加载回调中播放这条广告
        showInterstitial();
      },
      onInterstitialAdPlayStart: () {
        //广告成功展示，媒体可在此记录曝光。参数说明：adInfo（广告信息，具体可看其内部成员变量）。
        _flutterAdsPlugin.logd("loadInterstitial_onInterstitialAdPlayStart");
      },
      onInterstitialAdPlayEnd: () {
        //广告播放结束。
        _flutterAdsPlugin.logd("loadInterstitial_onInterstitialAdPlayEnd");
      },
      onInterstitialAdClicked: () {
        //广告被点击。
        _flutterAdsPlugin.logd("loadInterstitial_onInterstitialAdClicked");
      },
      onInterstitialAdClosed: () {
        //广告关闭。
        _flutterAdsPlugin.logd("loadInterstitial_onInterstitialAdClosed");
      },
      onInterstitialAdLoadError: (String code, String msg, String placementId) {
        //广告加载失败。参数说明：error（报错信息，具体可看其内部code和message）、placementId（报错的广告位Id）。
        _flutterAdsPlugin.logd(
          "loadInterstitial_onInterstitialAdLoadError=" +
              code +
              ":" +
              msg +
              ":" +
              placementId,
        );
      },
      onInterstitialAdPlayError: (String code, String msg, String placementId) {
        //广告播放出错。参数说明：error（报错信息，具体可看其内部code和message）、placementId（报错的广告位Id）。
        _flutterAdsPlugin.logd(
          "loadInterstitial_onInterstitialAdPlayError=" +
              code +
              ":" +
              msg +
              ":" +
              placementId,
        );
      },
    );
    setState(() {});
  }

  //show插屏广告
  Future<void> showInterstitial() async {
    _flutterAdsPlugin.logd("showInterstitial");
    _flutterAdsPlugin.showInterstitial();
    setState(() {});
  }

  //load激励视频广告
  Future<void> loadReward() async {
    Map option = {'test': 'test'};
    _flutterAdsPlugin.logd("loadReward");
    _flutterAdsPlugin.loadReward(
      '2868305903877175',
      'userId',
      option,
      onVideoAdLoadSuccess: (String placementId) {
        //广告成功加载。参数说明：placementId（广告位Id）。
        _flutterAdsPlugin.logd(
          "loadReward_onVideoAdLoadSuccess=" + placementId,
        );
        //广告成功加载回调中播放这条广告
        showReward();
      },
      onVideoAdPlayEnd: () {
        //广告播放结束。
        _flutterAdsPlugin.logd("loadReward_onVideoAdPlayEnd");
      },
      onVideoAdPlayStart: () {
        //广告成功展示，媒体可在此记录曝光。
        _flutterAdsPlugin.logd("loadReward_onVideoAdPlayStart");
      },
      onVideoAdClicked: () {
        //广告被点击。
        _flutterAdsPlugin.logd("loadReward_onVideoAdClicked");
      },
      onVideoRewarded: (String transId) {
        //广告获取奖励。参数说明： transId（标识本次广告播放行为的唯一id）、RewardVerify：奖励对象
        _flutterAdsPlugin.logd("loadReward_onVideoRewarded=" + transId);
      },
      onVideoAdClosed: () {
        //广告关闭。
        _flutterAdsPlugin.logd("loadReward_onVideoAdClosed");
      },
      onVideoAdLoadError: (String code, String msg, String placementId) {
        //广告加载失败。参数说明：error（报错信息，具体可看其内部code和message）、placementId（报错的广告位Id）。
        _flutterAdsPlugin.logd(
          "loadReward_onVideoAdLoadError=" +
              code +
              ":" +
              msg +
              ":" +
              placementId,
        );
      },
      onVideoAdPlayError: (String code, String msg, String placementId) {
        //广告播放出错。参数说明：error（报错信息，具体可看其内部code和message）、placementId（报错的广告位Id）。
        _flutterAdsPlugin.logd(
          "loadReward_onVideoAdPlayError=" +
              code +
              ":" +
              msg +
              ":" +
              placementId,
        );
      },
    );
    setState(() {});
  }

  //show激励视频广告
  Future<void> showReward() async {
    _flutterAdsPlugin.logd("showReward");
    Map option = {"func_type": 1, "key": "888"};
    _flutterAdsPlugin.showReward(option);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Plugin example app')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Container(
                width: 350,
                height: 200,
                color: Colors.red,
                child: AndroidView(
                  viewType: 'flutter_ads_plugin/feedview',
                  creationParams: const {
                    "codeId": "1720369284141436",
                    "channelName": "flutter_ads_plugin/feedview_callback",
                  },
                  creationParamsCodec: const StandardMessageCodec(),
                ),
              ),
              ElevatedButton(
                child: const Text('开屏广告load和show分开调用方法'),
                onPressed: () async {
                  await loadSplash();
                },
              ),
              ElevatedButton(
                child: const Text('插屏广告'),
                onPressed: () async {
                  await loadInterstitial();
                },
              ),
              ElevatedButton(
                child: const Text('激励视频广告'),
                onPressed: () async {
                  await loadReward();
                },
              ),
              Container(
                width: 350,
                height: 55,
                color: Colors.red,
                child: AndroidView(
                  viewType: 'flutter_ads_plugin/bannerview',
                  creationParams: const {
                    "codeId": "8918335087174889",
                    "channelName": "flutter_ads_plugin/bannerview_callback",
                  },
                  creationParamsCodec: const StandardMessageCodec(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

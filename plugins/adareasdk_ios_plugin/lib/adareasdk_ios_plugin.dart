import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

typedef AdCallBackMSG = void Function(String id, String msg);

class AdAreaSDKiOsPlugin {
  static const MethodChannel _methodChannel =
      MethodChannel('com.adareasdk.channel');
  static const EventChannel _eventChannel = EventChannel('com.adareasdk/event');

  static StreamSubscription<dynamic>? _sub;
  static AdCallBackMSG? _onAuth;
  static AdCallBackMSG? _onSplashLoad;
  static AdCallBackMSG? _onSplashClick;
  static AdCallBackMSG? _onSplashClose;
  static AdCallBackMSG? _onSplashECPM;
  static AdCallBackMSG? _onSplashError;
  static AdCallBackMSG? _onRewardExposure;
  static AdCallBackMSG? _onRewardCached;
  static AdCallBackMSG? _onRewardVerify;
  static AdCallBackMSG? _onRewardClick;
  static AdCallBackMSG? _onRewardClose;
  static AdCallBackMSG? _onRewardECPM;
  static AdCallBackMSG? _onRewardError;
  static AdCallBackMSG? _onInterstitialReady;
  static AdCallBackMSG? _onInterstitialRenderSuccess;
  static AdCallBackMSG? _onInterstitialComplete;
  static AdCallBackMSG? _onInterstitialClick;
  static AdCallBackMSG? _onInterstitialClose;
  static AdCallBackMSG? _onInterstitialECPM;
  static AdCallBackMSG? _onInterstitialError;
  static AdCallBackMSG? _onFullscreenReady;
  static AdCallBackMSG? _onFullscreenRenderSuccess;
  static AdCallBackMSG? _onFullscreenComplete;
  static AdCallBackMSG? _onFullscreenClick;
  static AdCallBackMSG? _onFullscreenClose;
  static AdCallBackMSG? _onFullscreenECPM;
  static AdCallBackMSG? _onFullscreenError;

  static void _ensureListening() {
    _sub ??= _eventChannel.receiveBroadcastStream().listen((event) {
      if (event is! Map) return;
      final name = (event['event'] ?? '').toString();
      final msg = (event['authorization'] ?? event['error'] ?? event['eCPM'] ?? '').toString();
      switch (name) {
        case 'adInit':
          _onAuth?.call('onAuthorizationMsg', msg.isEmpty ? '未知授权' : msg);
          break;
        case 'splashAdDidLoad':
          _onSplashLoad?.call(name, '');
          break;
        case 'splashAdDidClick':
          _onSplashClick?.call(name, '');
          break;
        case 'splashAdClosed':
          _onSplashClose?.call(name, '');
          break;
        case 'splashGetECPM':
          _onSplashECPM?.call(name, msg);
          break;
        case 'splashAdError':
          _onSplashError?.call(name, msg);
          break;
        case 'adVideoExposure':
          _onRewardExposure?.call(name, '');
          break;
        case 'adVideoCached':
          _onRewardCached?.call(name, '');
          break;
        case 'adVideoVerify':
          _onRewardVerify?.call(name, '');
          break;
        case 'adDidClick':
          // shared by reward/interstitial/fullscreen
          _onRewardClick?.call(name, '');
          _onInterstitialClick?.call(name, '');
          _onFullscreenClick?.call(name, '');
          break;
        case 'adDidClose':
          _onRewardClose?.call(name, '');
          _onInterstitialClose?.call(name, '');
          _onFullscreenClose?.call(name, '');
          break;
        case 'adrewardGetECPM':
          _onRewardECPM?.call(name, msg);
          break;
        case 'adrewardFailWithError':
          _onRewardError?.call(name, msg);
          break;
        case 'adVideoReady':
          _onInterstitialReady?.call(name, '');
          _onFullscreenReady?.call(name, '');
          break;
        case 'adRenderSuccess':
          _onInterstitialRenderSuccess?.call(name, '');
          _onFullscreenRenderSuccess?.call(name, '');
          break;
        case 'adVideoComplete':
          _onInterstitialComplete?.call(name, '');
          _onFullscreenComplete?.call(name, '');
          break;
        case 'adGetECPM':
          _onInterstitialECPM?.call(name, msg);
          _onFullscreenECPM?.call(name, msg);
          break;
        case 'adRenderFailWithError':
          _onInterstitialError?.call(name, msg);
          _onFullscreenError?.call(name, msg);
          break;
      }
    });
  }

  //广告SDK初始化注册及授权
  static void adInit(String appId, {AdCallBackMSG? onAuthorizationMsg}) {
    _onAuth = onAuthorizationMsg;
    _ensureListening();
    _methodChannel.invokeMethod('adInit', {'appId': appId});
  }

//开屏广告
  static void showSplashAd(
    String adId,
    int timeoutInterval, {
    AdCallBackMSG? onAdLoad,
    AdCallBackMSG? onAdClick,
    AdCallBackMSG? onAdClose,
    AdCallBackMSG? onAdGetECPM,
    AdCallBackMSG? onError,
  }) {
    _onSplashLoad = onAdLoad;
    _onSplashClick = onAdClick;
    _onSplashClose = onAdClose;
    _onSplashECPM = onAdGetECPM;
    _onSplashError = onError;
    _ensureListening();
    _methodChannel.invokeMethod('showSplashAd', {
      'adId': adId,
      'fetchDelay': timeoutInterval,
    });
  }

  //激励视频
  static void showRewardedAd(
    String adId, {
    String UserId = '0',
    Map<String, String> Extra = const {},
    AdCallBackMSG? onAdVideoExposure,
    AdCallBackMSG? onAdVideoCached,
    AdCallBackMSG? onAdVideoVerify,
    AdCallBackMSG? onAdDidClick,
    AdCallBackMSG? onAdDidClose,
    AdCallBackMSG? onAdrewardGetECPM,
    AdCallBackMSG? onAdrewardFailWithError,
  }) {
    _onRewardExposure = onAdVideoExposure;
    _onRewardCached = onAdVideoCached;
    _onRewardVerify = onAdVideoVerify;
    _onRewardClick = onAdDidClick;
    _onRewardClose = onAdDidClose;
    _onRewardECPM = onAdrewardGetECPM;
    _onRewardError = onAdrewardFailWithError;
    _ensureListening();
    _methodChannel.invokeMethod('showRewardVideoAd', {
      'adId': adId,
      'userId': UserId,
      'extra': Extra,
    });
  }

//插屏广告
  static void showInterstitialAd(
    String adId, {
    AdCallBackMSG? onAdVideoReady,
    AdCallBackMSG? onAdRenderSuccess,
    AdCallBackMSG? onAdVideoComplete,
    AdCallBackMSG? onAdDidClick,
    AdCallBackMSG? onAdDidClose,
    AdCallBackMSG? onAdGetECPM,
    AdCallBackMSG? onAdRenderFailWithError,
  }) {
    _onInterstitialReady = onAdVideoReady;
    _onInterstitialRenderSuccess = onAdRenderSuccess;
    _onInterstitialComplete = onAdVideoComplete;
    _onInterstitialClick = onAdDidClick;
    _onInterstitialClose = onAdDidClose;
    _onInterstitialECPM = onAdGetECPM;
    _onInterstitialError = onAdRenderFailWithError;
    _ensureListening();
    _methodChannel.invokeMethod('showInterstitialAd', {'adId': adId});
  }

//全屏广告
  static void showFullScreenAd(
    String adId, {
    AdCallBackMSG? onAdVideoReady,
    AdCallBackMSG? onAdRenderSuccess,
    AdCallBackMSG? onAdVideoComplete,
    AdCallBackMSG? onAdDidClick,
    AdCallBackMSG? onAdDidClose,
    AdCallBackMSG? onAdGetECPM,
    AdCallBackMSG? onAdRenderFailWithError,
  }) {
    _onFullscreenReady = onAdVideoReady;
    _onFullscreenRenderSuccess = onAdRenderSuccess;
    _onFullscreenComplete = onAdVideoComplete;
    _onFullscreenClick = onAdDidClick;
    _onFullscreenClose = onAdDidClose;
    _onFullscreenECPM = onAdGetECPM;
    _onFullscreenError = onAdRenderFailWithError;
    _ensureListening();
    _methodChannel.invokeMethod('showFullScreenAd', {'adId': adId});
  }

  /// [posId] 广告位 id
  /// [width] 宽度
  /// [height] 高度，0：代表自适应广告高度
  /// [count] 获取广告数量，建议 1~3 个
  static Future<List<int>> loadFeedAd(
    String posId, {
    int width = 375,
    int height = 0,
    int count = 1,
  }) async {
    final List<dynamic> result = await _methodChannel.invokeMethod(
      'loadFeedAd',
      {
        'posId': posId,
        'width': width,
        'count': count,
      },
    );
    return List<int>.from(result);
  }

  /// 清除信息流广告列表
  /// [list] 信息流广告 id 列表
  static Future<bool> clearFeedAd(List<int> list) async {
    final bool result = await _methodChannel.invokeMethod(
      'clearFeedAd',
      {
        'list': list,
      },
    );
    return result;
  }
}

/// Feed 信息流广告组件
class AdFeedWidget extends StatefulWidget {
  const AdFeedWidget({
    super.key,
    required this.posId,
    this.show = true,
    this.width = double.infinity,
    this.height = 128,
  });
  final String posId;
  final bool show;
  final double width, height;

  @override
  State<AdFeedWidget> createState() => _AdFeedWidgetState();
}

class _AdFeedWidgetState extends State<AdFeedWidget>
    with AutomaticKeepAliveClientMixin {
  final String viewType = 'AdArea-ads-feed';
  late Map<String, dynamic> creationParams;
  MethodChannel? _channel;
  double width = double.infinity;
  double height = 128;

  @override
  void initState() {
    width = widget.width;
    height = widget.height;
    creationParams = <String, dynamic>{
      'posId': widget.posId,
    };
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!widget.show || width <= 0 || height <= 0) {
      return const SizedBox.shrink();
    }
    final view = UiKitView(
      viewType: viewType,
      creationParams: creationParams,
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (id) {
        _channel = MethodChannel('$viewType/$id');
        _channel!.setMethodCallHandler(onMethodCallHandler);
      },
    );

    return SizedBox.fromSize(
      size: Size(width, height),
      child: view,
    );
  }

  @override
  bool get wantKeepAlive => true;

  Future<void> onMethodCallHandler(MethodCall call) async {
    if (call.method == 'setSize') {
      width = (call.arguments['width'] as num?)?.toDouble() ?? 0;
      height = (call.arguments['height'] as num?)?.toDouble() ?? 0;
      if (mounted) setState(() {});
    }
  }
}

//banner广告
class AdAreaAdBanner extends StatefulWidget {
  const AdAreaAdBanner({
    super.key,
    required this.posId,
    this.show = true,
    this.interval = 30,
    this.width = double.infinity,
    this.height = 128,
    this.originX = 0,
    this.originY = 0,
    required this.bannerMsgCallBack,
    this.BannerAdViewDidLoad,
    this.BannerAdViewDidClick,
    this.BannerAdViewDidRemoved,
    this.BannerAdViewWillExpose,
  });

  final void Function()? BannerAdViewDidRemoved;
  final void Function()? BannerAdViewWillExpose;
  final void Function()? BannerAdViewDidClick;
  final void Function()? BannerAdViewDidLoad;
  final AdCallBackMSG bannerMsgCallBack;
  final String posId;
  final int interval;
  final bool show;
  final double originX, originY, width, height;

  @override
  State<AdAreaAdBanner> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends State<AdAreaAdBanner>
    with AutomaticKeepAliveClientMixin {
  final String viewType = 'AdArea-ads-banner';
  late Map<String, dynamic> creationParams;
  MethodChannel? _channel;
  double width = 375;
  double height = 0;
  double originX = 0;
  double originY = 0;

  @override
  void initState() {
    creationParams = <String, dynamic>{
      'posId': widget.posId,
      'width': widget.width,
      'height': widget.height,
      'interval': widget.interval,
      'originX': widget.originX,
      'originY': widget.originY,
    };
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!widget.show) {
      return const SizedBox.shrink();
    }
    final view = UiKitView(
      viewType: viewType,
      creationParams: creationParams,
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (id) {
        _channel = MethodChannel('$viewType/$id');
        _channel!.setMethodCallHandler(onMethodCallHandler);
      },
    );
    return SizedBox.fromSize(
      size: Size(widget.width, widget.height > 0 ? widget.height : 128),
      child: view,
    );
  }

  @override
  bool get wantKeepAlive => true;

  Future<void> onMethodCallHandler(MethodCall call) async {
    final method = call.method;
    if (method == 'setSize') {
      width = (call.arguments['width'] as num?)?.toDouble() ?? width;
      height = (call.arguments['height'] as num?)?.toDouble() ?? height;
      if (mounted) setState(() {});
    } else if (method == 'Load' || method == 'onAdLoad') {
      widget.BannerAdViewDidLoad?.call();
    } else if (method == 'Click' || method == 'onAdClick') {
      widget.BannerAdViewDidClick?.call();
    } else if (method == 'Close' || method == 'onAdClose') {
      widget.BannerAdViewDidRemoved?.call();
    } else if (method == 'Show' || method == 'onAdExposure') {
      widget.BannerAdViewWillExpose?.call();
    }
    widget.bannerMsgCallBack(method, (call.arguments ?? '').toString());
  }
}

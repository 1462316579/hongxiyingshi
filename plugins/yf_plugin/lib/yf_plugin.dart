import 'dart:async';
import 'dart:io';

import 'package:adareasdk_ios_plugin/adareasdk_ios_plugin.dart';
import 'package:flutter/cupertino.dart';
import 'package:yf_plugin/splash/splash_view.dart';

import 'banner/banner.dart';
import 'flutter_plugin_platform_interface.dart';
import 'native/native_express.dart';
import 'native/native_unified.dart';
import '../callback/ad_callback.dart';

class YFPlugin {
  Future<String?> getPlatformVersion() {
    if (Platform.isIOS) return Future.value('ios');
    return FlutterPluginPlatform.instance.getPlatformVersion();
  }

  /// 初始化。[timeout] 是初始化超时，不传用库的默认值（5 秒）。
  /// [noFillBackoff] 是连续无填充退避的开关：不传用库的默认值（插件 1.2.2 起开启），传 false 关闭，传 true 开启。
  /// 两个都不传时与原来完全一样。
  Future<bool?> initSdk(
    String appId, {
    Duration? timeout,
    bool? noFillBackoff,
  }) {
    if (Platform.isIOS) {
      final completer = Completer<bool?>();
      Timer? timer;
      timer = Timer(timeout ?? const Duration(seconds: 5), () {
        if (!completer.isCompleted) completer.complete(false);
      });
      try {
        AdAreaSDKiOsPlugin.adInit(appId, onAuthorizationMsg: (id, msg) {
          if (completer.isCompleted) return;
          timer?.cancel();
          completer.complete(
              msg.contains('成功') || msg.toLowerCase().contains('success'));
        });
      } catch (e) {
        timer.cancel();
        if (!completer.isCompleted) completer.complete(false);
      }
      return completer.future;
    }
    return FlutterPluginPlatform.instance.initSdk(
      appId,
      timeout: timeout,
      noFillBackoff: noFillBackoff,
    );
  }

  Future<String?> reward(String adId) {
    return rewardWithExtra(adId, const <String, String>{});
  }

  Future<String?> rewardWithExtra(String adId, Map<String, String> extra) {
    if (Platform.isIOS) {
      final completer = Completer<String?>();
      var rewarded = false;
      AdAreaSDKiOsPlugin.showRewardedAd(
        adId,
        Extra: extra,
        onAdVideoVerify: (id, msg) {
          rewarded = true;
        },
        onAdDidClose: (id, msg) {
          if (!completer.isCompleted) {
            completer.complete(rewarded ? 'reward' : 'close');
          }
        },
        onAdrewardFailWithError: (id, msg) {
          if (!completer.isCompleted) completer.complete('error:$msg');
        },
      );
      return completer.future;
    }
    return FlutterPluginPlatform.instance.rewardWithExtra(adId, extra);
  }

  Future<String?> unifiedInterstitialAd(String adId) {
    if (Platform.isIOS) {
      final completer = Completer<String?>();
      AdAreaSDKiOsPlugin.showInterstitialAd(
        adId,
        onAdDidClose: (id, msg) {
          if (!completer.isCompleted) completer.complete('close');
        },
        onAdRenderFailWithError: (id, msg) {
          if (!completer.isCompleted) completer.complete('error:$msg');
        },
      );
      return completer.future;
    }
    return FlutterPluginPlatform.instance.unifiedInterstitialAd(adId);
  }

  Widget bannerView({
    required double viewWidth,
    required double viewHeight,
    required String adId,
    bool? downloadConfirm,
    YFBannerCallBack? callBack,
  }) {
    if (Platform.isIOS) {
      return AdAreaAdBanner(
        posId: adId,
        width: viewWidth,
        height: viewHeight,
        show: true,
        bannerMsgCallBack: (id, msg) {
          // generic callback
        },
        BannerAdViewDidLoad: () => callBack?.onLoad?.call(),
        BannerAdViewDidClick: () => callBack?.onClick?.call(),
        BannerAdViewDidRemoved: () => callBack?.onClose?.call(),
        BannerAdViewWillExpose: () => callBack?.onExposure?.call(),
      );
    }
    return BannerView(
      viewWidth: viewWidth,
      viewHeight: viewHeight,
      adId: adId,
      callBack: callBack,
    );
  }

  Widget nativeAdVIew({
    required double viewWidth,
    required double viewHeight,
    required String adId,
    YFExpressCallBack? callBack,
  }) {
    if (Platform.isIOS) {
      return _IosFeedAdView(
        adId: adId,
        viewWidth: viewWidth,
        viewHeight: viewHeight,
        callBack: callBack,
      );
    }
    return NativeExpressView(
      viewWidth: viewWidth,
      viewHeight: viewHeight,
      adId: adId,
      callBack: callBack,
    );
  }

  Widget nativeUnifiedAdVIew({
    required double viewWidth,
    required double viewHeight,
    required String adId,
    YFExpressCallBack? callBack,
  }) {
    // iOS uses the same feed implementation.
    return nativeAdVIew(
      viewWidth: viewWidth,
      viewHeight: viewHeight,
      adId: adId,
      callBack: callBack,
    );
  }

  Widget splashAdView({required String adId, YFSplashCallBack? callBack}) {
    if (Platform.isIOS) {
      return _IosSplashAdView(adId: adId, callBack: callBack);
    }
    return SplashAdView(adId: adId, callBack: callBack);
  }
}

class _IosSplashAdView extends StatefulWidget {
  const _IosSplashAdView({required this.adId, this.callBack});
  final String adId;
  final YFSplashCallBack? callBack;

  @override
  State<_IosSplashAdView> createState() => _IosSplashAdViewState();
}

class _IosSplashAdViewState extends State<_IosSplashAdView> {
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    AdAreaSDKiOsPlugin.showSplashAd(
      widget.adId,
      5,
      onAdLoad: (id, msg) => widget.callBack?.onLoad?.call(),
      onAdClick: (id, msg) => widget.callBack?.onClick?.call(),
      onAdClose: (id, msg) {
        if (mounted && !_closed) {
          setState(() => _closed = true);
        }
        widget.callBack?.onClose?.call();
      },
      onError: (id, msg) {
        if (mounted && !_closed) {
          setState(() => _closed = true);
        }
        widget.callBack?.onError?.call(-1, msg);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_closed) return const SizedBox.shrink();
    return const SizedBox.expand();
  }
}

class _IosFeedAdView extends StatefulWidget {
  const _IosFeedAdView({
    required this.adId,
    required this.viewWidth,
    required this.viewHeight,
    this.callBack,
  });

  final String adId;
  final double viewWidth;
  final double viewHeight;
  final YFExpressCallBack? callBack;

  @override
  State<_IosFeedAdView> createState() => _IosFeedAdViewState();
}

class _IosFeedAdViewState extends State<_IosFeedAdView> {
  String? _posId;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ids = await AdAreaSDKiOsPlugin.loadFeedAd(
        widget.adId,
        width: widget.viewWidth.toInt(),
        height: widget.viewHeight.toInt(),
        count: 1,
      );
      if (!mounted) return;
      if (ids.isNotEmpty) {
        setState(() => _posId = ids.first.toString());
        widget.callBack?.onLoad?.call();
      } else {
        setState(() => _failed = true);
        widget.callBack?.onError?.call(-1, 'no fill');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _failed = true);
      widget.callBack?.onError?.call(-1, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const SizedBox.shrink();
    final posId = _posId;
    if (posId == null) {
      return SizedBox(width: widget.viewWidth, height: widget.viewHeight);
    }
    return AdFeedWidget(
      posId: posId,
      width: widget.viewWidth,
      height: widget.viewHeight,
      show: true,
    );
  }
}

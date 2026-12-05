import 'package:flutter/cupertino.dart';
import 'package:yf_plugin/splash/splash_view.dart';

import 'banner/banner.dart';
import 'flutter_plugin_platform_interface.dart';
import 'native/native_express.dart';
import 'native/native_unified.dart';
import '../callback/ad_callback.dart';

class YFPlugin {
  Future<String?> getPlatformVersion() {
    return FlutterPluginPlatform.instance.getPlatformVersion();
  }

  /// 初始化。[timeout] 是初始化超时，不传用库的默认值（5 秒）。
  /// [noFillBackoff] 是连续无填充退避的开关：不传用库的默认值（插件 1.2.2 起开启），传 false 关闭，传 true 开启。
  /// 两个都不传时与原来完全一样。
  Future<bool?> initSdk(String appId,
      {Duration? timeout, bool? noFillBackoff}) {
    return FlutterPluginPlatform.instance
        .initSdk(appId, timeout: timeout, noFillBackoff: noFillBackoff);
  }

  Future<String?> reward(String adId) {
    return FlutterPluginPlatform.instance.reward(adId);
  }

  Future<String?> rewardWithExtra(String adId, Map<String, String> extra) {
    return FlutterPluginPlatform.instance.rewardWithExtra(adId, extra);
  }

  Future<String?> unifiedInterstitialAd(String adId) {
    return FlutterPluginPlatform.instance.unifiedInterstitialAd(adId);
  }

  Widget bannerView(
      {required double viewWidth,
      required double viewHeight,
      required String adId,
      bool? downloadConfirm,
      YFBannerCallBack? callBack}) {
    return BannerView(
        viewWidth: viewWidth,
        viewHeight: viewHeight,
        adId: adId,
        callBack: callBack);
  }

  Widget nativeAdVIew(
      {required double viewWidth,
      required double viewHeight,
      required String adId,
      YFExpressCallBack? callBack}) {
    return NativeExpressView(
      viewWidth: viewWidth,
      viewHeight: viewHeight,
      adId: adId,
      callBack: callBack,
    );
  }

  Widget nativeUnifiedAdVIew(
      {required double viewWidth,
      required double viewHeight,
      required String adId,
      YFExpressCallBack? callBack}) {
    return NativeUnifiedView(
      viewWidth: viewWidth,
      viewHeight: viewHeight,
      adId: adId,
      callBack: callBack,
    );
  }

  Widget splashAdView({required String adId, YFSplashCallBack? callBack}) {
    return SplashAdView(
      adId: adId,
      callBack: callBack,
    );
  }
}

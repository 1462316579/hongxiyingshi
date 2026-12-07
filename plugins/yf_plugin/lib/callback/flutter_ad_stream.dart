import 'dart:async';

import 'package:flutter/services.dart';

import '../callback/ad_callback.dart';

import '../ad_code.dart';

const EventChannel adEventEvent = EventChannel(
  "com.yufeng.flutter_plugin/adEvent",
);

class FlutterAdStream {
  static StreamSubscription initAdStream({
    YFRewardCallBack? flutterRewardCallback,
    YFInterstitialCallBack? interstitialCallBack,
  }) {
    StreamSubscription _adStream = adEventEvent.receiveBroadcastStream().listen(
      (event) {
        switch (event[FlutterAdType.adType]) {
          //激励广告
          case FlutterAdType.rewardAd:
            switch (event[AdMethod.onAdMethod]) {
              case AdMethod.onLoaded:
                if (flutterRewardCallback?.onLoad != null) {
                  flutterRewardCallback?.onLoad!();
                }
                break;
              case AdMethod.onExposure:
                if (flutterRewardCallback?.onExposure != null) {
                  flutterRewardCallback?.onExposure!();
                }
                break;
              case AdMethod.onClick:
                if (flutterRewardCallback?.onClick != null) {
                  flutterRewardCallback?.onClick!();
                }
                break;
              case AdMethod.onClose:
                if (flutterRewardCallback?.onClose != null) {
                  flutterRewardCallback?.onClose!();
                }
                break;
              case AdMethod.onVideoComplete:
                if (flutterRewardCallback?.onVideoComplete != null) {
                  flutterRewardCallback?.onVideoComplete!();
                }
                break;
              case AdMethod.onReward:
                if (flutterRewardCallback?.onReward != null) {
                  flutterRewardCallback?.onReward!();
                }
                break;
              case AdMethod.onError:
                if (flutterRewardCallback?.onError != null) {
                  flutterRewardCallback?.onError!(
                    event["code"],
                    event["message"],
                  );
                }
                break;
            }
            break;
          //插屏广告
          case FlutterAdType.fullUnifiedInterstitialAd:
            switch (event[AdMethod.onAdMethod]) {
              case AdMethod.onExposure:
                if (interstitialCallBack?.onExposure != null) {
                  interstitialCallBack?.onExposure!();
                }
                break;
              case AdMethod.onClick:
                if (interstitialCallBack?.onClick != null) {
                  interstitialCallBack?.onClick!();
                }
                break;
              case AdMethod.onClose:
                if (interstitialCallBack?.onClose != null) {
                  interstitialCallBack?.onClose!();
                }
                break;
              case AdMethod.onLoaded:
                if (interstitialCallBack?.onLoad != null) {
                  interstitialCallBack?.onLoad!();
                }
                break;

              case AdMethod.onError:
                if (interstitialCallBack?.onError != null) {
                  interstitialCallBack?.onError!(
                    event["code"],
                    event["message"],
                  );
                }
            }
            break;
        }
      },
    );

    return _adStream;
  }

  static void deleteAdStream(StreamSubscription stream) {
    stream.cancel();
  }
}

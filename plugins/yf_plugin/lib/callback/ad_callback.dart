// 加载
typedef TOnLoad = void Function();

//展示
typedef TOnExposure = void Function();

//关闭
typedef TOnClose = void Function();

//错误
typedef TOnError = void Function(int code, dynamic message);

//点击
typedef TOnClick = void Function();

//激励
typedef TOnReward = void Function();

//视频播放完成
typedef TOnVideoComplete = void Function();

//激励
class YFRewardCallBack {
  TOnLoad? onLoad;
  TOnClick? onClick;
  TOnClose? onClose;
  TOnExposure? onExposure;
  TOnReward? onReward;
  TOnVideoComplete? onVideoComplete;
  TOnError? onError;

  YFRewardCallBack({
    this.onLoad,
    this.onError,
    this.onExposure,
    this.onClose,
    this.onClick,
    this.onVideoComplete,
    this.onReward,
  });
}

//插屏
class YFInterstitialCallBack {
  TOnLoad? onLoad;
  TOnClick? onClick;
  TOnClose? onClose;
  TOnExposure? onExposure;
  TOnError? onError;

  YFInterstitialCallBack({
    this.onLoad,
    this.onError,
    this.onExposure,
    this.onClose,
    this.onClick,
  });
}

//banner
class YFBannerCallBack {
  TOnLoad? onLoad;
  TOnClick? onClick;
  TOnClose? onClose;
  TOnExposure? onExposure;
  TOnError? onError;
  YFBannerCallBack({
    this.onLoad,
    this.onError,
    this.onExposure,
    this.onClose,
    this.onClick,
  });
}

//开屏
class YFSplashCallBack {
  TOnLoad? onLoad;
  TOnClick? onClick;
  TOnClose? onClose;
  TOnExposure? onExposure;
  TOnError? onError;
  YFSplashCallBack({
    this.onLoad,
    this.onError,
    this.onExposure,
    this.onClose,
    this.onClick,
  });
}

//信息流
class YFExpressCallBack {
  TOnLoad? onLoad;
  TOnClick? onClick;
  TOnClose? onClose;
  TOnExposure? onExposure;
  TOnError? onError;

  YFExpressCallBack({
    this.onLoad,
    this.onError,
    this.onExposure,
    this.onClose,
    this.onClick,
  });
}

class FlutterAdType {
  static const String adType = "adType";

  ///激励广告
  static const String rewardAd = "RewardVideoAd";

  ///插屏广告
  static const String fullUnifiedInterstitialAd = "UnifiedInterstitialAd";
}

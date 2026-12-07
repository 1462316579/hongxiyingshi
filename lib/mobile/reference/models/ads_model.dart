import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_unionad/flutter_unionad.dart';
import 'package:yf_plugin/callback/ad_callback.dart';
import 'package:yf_plugin/callback/flutter_ad_stream.dart';
import 'package:yf_plugin/yf_plugin.dart';
import 'package:flutter_ads_plugin/flutter_ads_plugin.dart';
import 'package:idsfun/mobile/reference/ads/ads_config.dart';
import 'package:idsfun/mobile/reference/utils/platform_support.dart';
import 'package:idsfun/mobile/core/api/mobile_api.dart';

class CustomAdvert {
  final int id;
  final String name;
  final int position;
  final String content; // image/url
  final int reqType;
  final String reqContent; // click link
  final int sort;
  final int uiMode;
  const CustomAdvert({
    required this.id,
    required this.name,
    required this.position,
    required this.content,
    required this.reqType,
    required this.reqContent,
    required this.sort,
    required this.uiMode,
  });
  factory CustomAdvert.fromJson(Map<String, dynamic> j) => CustomAdvert(
    id: int.tryParse('${j['id'] ?? 0}') ?? 0,
    name: (j['name'] ?? '').toString(),
    position: int.tryParse('${j['position'] ?? 0}') ?? 0,
    content: (j['content'] ?? '').toString(),
    reqType: int.tryParse('${j['req_type'] ?? 0}') ?? 0,
    reqContent: (j['req_content'] ?? '').toString(),
    sort: int.tryParse('${j['sort'] ?? 0}') ?? 0,
    uiMode: int.tryParse('${j['ui_mode'] ?? 0}') ?? 0,
  );
}

/// 广告管理器。
///
/// 广告位 ID 不再硬编码，统一来自后台「第三方广告」配置：
/// `/v1/advert/config` -> AdsConfig。未配置或未开启时不展示任何广告。
/// 支持穿山甲(flutter_unionad, sdk_id=2) 和 雨枫/Adarea(yf_plugin, sdk_id=4)。
class AdsManager {
  static final AdsManager _instance = AdsManager._internal();
  factory AdsManager() => instance;
  static final AdsManager instance = _instance;
  AdsManager._internal();

  bool _initialized = false;
  bool _yfInitialized = false;
  bool _adMillInitialized = false;
  bool get initialized => _initialized || _yfInitialized || _adMillInitialized;
  bool get yfInitialized => _yfInitialized;
  bool get adMillInitialized => _adMillInitialized;
  bool get pangleInitialized => _initialized;

  final YFPlugin _yfPlugin = YFPlugin();
  StreamSubscription? _yfAdStream;
  final FlutterAdsPlugin _adMillPlugin = FlutterAdsPlugin();

  /// 配置加载/SDK 注册完成后翻转，驱动广告位重建。
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  DateTime? _lastInterstitialAt;
  int _detailOpenCount = 0;
  DateTime? _lastDetailRewardAt;
  DateTime? _lastDownloadRewardAt;
  DateTime? _lastCuigengRewardAt;

  bool _intervalPassed(DateTime? last, int seconds) {
    if (seconds <= 0) return true;
    if (last == null) return true;
    return DateTime.now().difference(last).inSeconds >= seconds;
  }

  Future<void> maybeShowHomeInsertAd() async {
    if (!AdsConfig.adHomeInsertEnabled) return;
    await showInterstitialAd(throttled: true);
  }

  /// 播放/详情页触发：优先按配置弹激励视频（间隔秒，-1禁用），否则按次数弹插屏。
  Future<void> maybeShowDetailAd() async {
    _detailOpenCount++;
    final rewardInterval = AdsConfig.adDetailRewardIntervalSeconds;
    final canReward =
        rewardInterval >= 0 &&
        _intervalPassed(_lastDetailRewardAt, rewardInterval);
    if (canReward) {
      try {
        await showRewardAd();
        _lastDetailRewardAt = DateTime.now();
        return; // 弹激励视频时不再弹插屏
      } catch (e) {
        debugPrint('详情页激励视频失败，回退插屏: $e');
      }
    }
    final n = AdsConfig.adDetailInsertTimes;
    if (n > 0 && _detailOpenCount % n == 0) {
      await showInterstitialAd(throttled: true);
    }
  }

  Future<bool> maybeShowDownloadRewardAd() async {
    final interval = AdsConfig.adDownloadRewardIntervalSeconds;
    if (interval < 0) return true; // -1 不展示，直接允许
    if (!_intervalPassed(_lastDownloadRewardAt, interval)) return true;
    try {
      await showRewardAd();
      _lastDownloadRewardAt = DateTime.now();
      return true;
    } catch (e) {
      debugPrint('下载激励视频失败: $e');
      return false;
    }
  }

  Future<bool> maybeShowCuigengRewardAd() async {
    final interval = AdsConfig.adCuigengRewardIntervalSeconds;
    if (interval < 0) return true;
    if (!_intervalPassed(_lastCuigengRewardAt, interval)) return true;
    try {
      await showRewardAd();
      _lastCuigengRewardAt = DateTime.now();
      return true;
    } catch (e) {
      debugPrint('催更激励视频失败: $e');
      return false;
    }
  }

  List<CustomAdvert> _customAdverts = const [];
  List<CustomAdvert> get customAdverts => _customAdverts;
  List<CustomAdvert> customAdvertsForPosition(
    int position, {
    bool dark = false,
  }) {
    final mode = dark ? 2 : 1;
    return _customAdverts
        .where(
          (a) =>
              a.position == position &&
              (a.uiMode == 0 || a.uiMode == mode) &&
              a.content.trim().isNotEmpty,
        )
        .toList();
  }

  bool get enableBanner =>
      !isDesktopPlatform &&
      (AdsConfig.pangleEnabled ||
          AdsConfig.yfEnabled ||
          AdsConfig.adMillEnabled);
  bool get enableReward =>
      !isDesktopPlatform &&
      (AdsConfig.pangleEnabled ||
          AdsConfig.yfEnabled ||
          AdsConfig.adMillEnabled);
  bool get enableSplash =>
      !isDesktopPlatform &&
      (AdsConfig.pangleEnabled ||
          AdsConfig.yfEnabled ||
          AdsConfig.adMillEnabled);

  /// 拉取广告配置并注册广告 SDK。任何失败都不影响 APP 启动。
  void _ensureYfAdStream() {
    _yfAdStream ??= FlutterAdStream.initAdStream(
      interstitialCallBack: YFInterstitialCallBack(
        onLoad: () => debugPrint('雨枫插屏广告读取'),
        onClick: () => debugPrint('雨枫插屏广告点击'),
        onClose: () => debugPrint('雨枫插屏广告关闭'),
        onError: (code, msg) => debugPrint('雨枫插屏广告错误: $code $msg'),
        onExposure: () => debugPrint('雨枫插屏广告展示'),
      ),
      flutterRewardCallback: YFRewardCallBack(
        onLoad: () => debugPrint('激励广告读取'),
        onExposure: () => debugPrint('激励广告展示'),
        onClick: () => debugPrint('激励广告点击'),
        onClose: () => debugPrint('激励广告关闭'),
        onError: (code, message) =>
            debugPrint('激励广告错误，code:$code,msg:$message'),
        onVideoComplete: () => debugPrint('激励播放完成'),
        onReward: () => debugPrint('激励回调'),
      ),
    );
  }

  Future<void> init() async {
    if (isDesktopPlatform) {
      debugPrint('桌面端跳过广告 SDK');
      return;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      // iOS 暂不接入 SDK 广告，避免插件初始化导致启动异常。
      debugPrint('iOS 暂不初始化 SDK 广告');
      try {
        final data = await MobileApi.instance.getLegacy(
          '/v1/advert/config?platform=mobile',
        );
        if (data is Map) {
          final adv = data['adverts'];
          if (adv is List) {
            _customAdverts = adv
                .whereType<Map>()
                .map((e) => CustomAdvert.fromJson(Map<String, dynamic>.from(e)))
                .toList();
          }
        }
      } catch (e) {
        debugPrint('iOS 加载自定义广告配置失败: $e');
      }
      revision.value++;
      return;
    }
    if (AdsConfig.loaded &&
        (_initialized || _yfInitialized || _adMillInitialized)) {
      // 已初始化过，仍允许后续重试未初始化的 SDK
    }
    try {
      final data = await MobileApi.instance.getLegacy(
        '/v1/advert/config?platform=mobile',
      );
      if (data is Map) {
        final cfg = data['config'];
        if (cfg is Map) AdsConfig.applyConfig(cfg);
        final configs = data['list'] is List ? data['list'] : data;
        if (configs is List) AdsConfig.apply(configs);
        final adv = data['adverts'];
        if (adv is List) {
          _customAdverts = adv
              .whereType<Map>()
              .map((e) => CustomAdvert.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      } else if (data is List) {
        AdsConfig.apply(data);
      }
    } catch (e) {
      debugPrint('加载广告配置失败: $e');
    }
    revision.value++;

    await _initPangle();
    await _initYf();
    await _initAdMill();
  }

  Future<void> _initPangle() async {
    if (_initialized) return;
    if (!AdsConfig.pangleEnabled || AdsConfig.pangleAppId.isEmpty) {
      debugPrint('穿山甲广告未开启或未配置 appId，跳过 SDK 注册');
      return;
    }
    try {
      final result = await FlutterUnionad.register(
        androidAppId: AdsConfig.pangleAppId,
        iosAppId: AdsConfig.pangleAppId,
        ohosAppId: AdsConfig.pangleAppId,
        appName: 'com.ovofun.vedio',
        useMediation: false,
        paid: false,
        allowShowNotify: true,
        debug: false,
        supportMultiProcess: false,
        androidPrivacy: AndroidPrivacy(
          isCanUseLocation: false,
          lat: 0.0,
          lon: 0.0,
          isCanUsePhoneState: false,
          imei: '',
          isCanUseWifiState: false,
          macAddress: '',
          isCanUseWriteExternal: false,
          oaid: '',
          alist: false,
          isCanUseAndroidId: false,
          androidId: '',
          isCanUsePermissionRecordAudio: false,
          isLimitPersonalAds: false,
          isProgrammaticRecommend: false,
        ),
        iosPrivacy: IOSPrivacy(
          limitPersonalAds: false,
          limitProgrammaticAds: false,
          forbiddenCAID: false,
        ),
      );
      _initialized = result == true;
      revision.value++;
      debugPrint('穿山甲 SDK 注册结果: $_initialized');
    } catch (e) {
      debugPrint('穿山甲 SDK 注册失败: $e');
    }
  }

  Future<void> _initYf() async {
    if (_yfInitialized) return;
    if (!AdsConfig.yfEnabled || AdsConfig.yfAppId.isEmpty) {
      debugPrint('雨枫广告未开启或未配置 appId，跳过 SDK 注册');
      return;
    }
    try {
      _yfAdStream?.cancel();
      _yfAdStream = FlutterAdStream.initAdStream(
        flutterRewardCallback: YFRewardCallBack(
          onLoad: () => debugPrint('雨枫激励广告加载'),
          onExposure: () => debugPrint('雨枫激励广告曝光'),
          onClick: () => debugPrint('雨枫激励广告点击'),
          onClose: () => debugPrint('雨枫激励广告关闭'),
          onError: (code, message) => debugPrint('雨枫激励广告错误: $code $message'),
          onVideoComplete: () => debugPrint('雨枫激励视频播放完成'),
          onReward: () => debugPrint('雨枫激励回调'),
        ),
        interstitialCallBack: YFInterstitialCallBack(
          onLoad: () => debugPrint('雨枫插屏广告加载'),
          onExposure: () => debugPrint('雨枫插屏广告曝光'),
          onClick: () => debugPrint('雨枫插屏广告点击'),
          onClose: () => debugPrint('雨枫插屏广告关闭'),
          onError: (code, msg) => debugPrint('雨枫插屏广告错误: $code $msg'),
        ),
      );
      final ok = await _yfPlugin.initSdk(AdsConfig.yfAppId);
      _yfInitialized = ok == true;
      revision.value++;
      debugPrint('雨枫 SDK 初始化结果: $_yfInitialized');
    } catch (e) {
      debugPrint('雨枫 SDK 初始化失败: $e');
    }
  }

  Future<void> _initAdMill() async {
    if (_adMillInitialized) return;
    if (!AdsConfig.adMillEnabled || AdsConfig.adMillAppId.isEmpty) {
      debugPrint('Ad-Mill广告未开启或未配置 appId，跳过 SDK 注册');
      return;
    }
    try {
      _adMillPlugin.initAd(AdsConfig.adMillAppId, 1);
      _adMillInitialized = true;
      revision.value++;
      debugPrint('Ad-Mill SDK 初始化完成');
    } catch (e) {
      debugPrint('Ad-Mill SDK 初始化失败: $e');
    }
  }

  /// 横幅广告位。未配置或未启用时返回空组件，不影响布局。
  Widget bannerAdWidget({bool enabled = true}) {
    if (isDesktopPlatform || !enabled) return const SizedBox.shrink();
    return ValueListenableBuilder<int>(
      valueListenable: revision,
      builder: (context, _, __) {
        final yfId = AdsConfig.slot(AdsConfig.yfBannerId);
        if (_yfInitialized && yfId.isNotEmpty) {
          return _CollapsibleAd(
            width: 360,
            height: 56,
            margin: const EdgeInsets.symmetric(vertical: 8),
            builder: (onShow, onHide) => _yfPlugin.bannerView(
              viewWidth: 360,
              viewHeight: 56,
              adId: yfId,
              callBack: YFBannerCallBack(
                onLoad: onShow,
                onExposure: onShow,
                onClose: onHide,
                onError: (code, message) {
                  debugPrint('雨枫banner错误: $code $message');
                  onHide();
                },
              ),
            ),
          );
        }
        final adMillBannerId = AdsConfig.slot(AdsConfig.adMillBannerId);
        if (_adMillInitialized && adMillBannerId.isNotEmpty) {
          final channelName =
              'flutter_ads_plugin/bannerview_callback_${DateTime.now().millisecondsSinceEpoch}';
          return _CollapsibleAd(
            width: 350,
            height: 55,
            margin: const EdgeInsets.symmetric(vertical: 8),
            builder: (onShow, onHide) => AndroidView(
              viewType: 'flutter_ads_plugin/bannerview',
              creationParams: {
                'codeId': adMillBannerId,
                'channelName': channelName,
              },
              creationParamsCodec: const StandardMessageCodec(),
              onPlatformViewCreated: (_) => onShow(),
            ),
          );
        }
        final pangleId = AdsConfig.slot(AdsConfig.pangleBannerId);
        if (_initialized && pangleId.isNotEmpty) {
          return _CollapsibleAd(
            width: 360,
            height: 120,
            margin: const EdgeInsets.symmetric(vertical: 8),
            builder: (onShow, onHide) => FlutterUnionad.bannerAdView(
              androidCodeId: pangleId,
              iosCodeId: pangleId,
              expressViewWidth: 360,
              expressViewHeight: 120,
              callBack: FlutterUnionadBannerCallBack(
                onShow: () => onShow(),
                onFail: (error) {
                  debugPrint('banner广告加载失败: $error');
                  onHide();
                },
              ),
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  /// 开屏广告。未配置或后端关闭时返回空。
  Widget splashAdWidget({YFSplashCallBack? callBack}) {
    if (isDesktopPlatform || !AdsConfig.adSplashEnabled) {
      return const SizedBox.shrink();
    }
    final yfId = AdsConfig.slot(AdsConfig.yfSplashId);
    if (_yfInitialized && yfId.isNotEmpty) {
      return _yfPlugin.splashAdView(adId: yfId, callBack: callBack);
    }
    final adMillId = AdsConfig.slot(AdsConfig.adMillSplashId);
    if (_adMillInitialized && adMillId.isNotEmpty) {
      // Ad-Mill 开屏为原生全屏调用，无 Flutter widget。
      _adMillPlugin.loadAndShowSplash(
        adMillId,
        onSplashClosed: () => debugPrint('Ad-Mill开屏关闭'),
        onSplashAdFailToLoad: (code, msg, pid) =>
            debugPrint('Ad-Mill开屏失败: $code $msg'),
      );
    }
    return const SizedBox.shrink();
  }

  bool get hasRewardAd {
    if (isDesktopPlatform) return false;
    final yfId = AdsConfig.slot(AdsConfig.yfRewardId);
    if (AdsConfig.yfEnabled && yfId.isNotEmpty) return true;
    final adMillId = AdsConfig.slot(AdsConfig.adMillRewardId);
    if (AdsConfig.adMillEnabled && adMillId.isNotEmpty) return true;
    final pangleId = AdsConfig.slot(AdsConfig.pangleRewardId);
    if (AdsConfig.pangleEnabled && pangleId.isNotEmpty) return true;
    return false;
  }

  /// 预加载激励视频（如下载/解锁场景可复用）。
  Future<void> loadRewardAd() async {
    final pangleId = AdsConfig.slot(AdsConfig.pangleRewardId);
    if (_initialized && pangleId.isNotEmpty) {
      try {
        await FlutterUnionad.loadRewardVideoAd(
          androidCodeId: pangleId,
          iosCodeId: pangleId,
          rewardName: '奖励',
          rewardAmount: 1,
          userID: '',
        );
      } catch (e) {
        debugPrint('激励视频预加载失败: $e');
      }
    }
  }

  /// 展示激励视频；未配置时直接返回，调用方不应发放奖励。
  Future<void> showRewardAd({Map<String, String>? extra}) async {
    if (!AdsConfig.loaded) await init();
    if (!_yfInitialized && !_adMillInitialized && !_initialized) await init();

    final yfId = AdsConfig.slot(AdsConfig.yfRewardId);
    if (AdsConfig.yfEnabled && yfId.isNotEmpty) {
      if (!_yfInitialized) await _initYf();
      if (_yfInitialized) {
        try {
          _ensureYfAdStream();
          final res = extra != null && extra.isNotEmpty
              ? await _yfPlugin.rewardWithExtra(yfId, extra)
              : await _yfPlugin.reward(yfId);
          debugPrint('雨枫激励广告调用结果: $res');
          return;
        } catch (e) {
          debugPrint('雨枫激励视频展示失败: $e');
          rethrow;
        }
      }
    }

    final adMillId = AdsConfig.slot(AdsConfig.adMillRewardId);
    if (AdsConfig.adMillEnabled && adMillId.isNotEmpty) {
      if (!_adMillInitialized) await _initAdMill();
      if (_adMillInitialized) {
        try {
          _adMillPlugin.loadReward(
            adMillId,
            '',
            extra ?? <String, String>{},
            onVideoAdLoadSuccess: (_) =>
                _adMillPlugin.showReward(<String, dynamic>{}),
            onVideoAdLoadError: (code, msg, pid) =>
                debugPrint('Ad-Mill激励加载失败: $code $msg'),
          );
          return;
        } catch (e) {
          debugPrint('Ad-Mill激励视频展示失败: $e');
          rethrow;
        }
      }
    }

    final pangleId = AdsConfig.slot(AdsConfig.pangleRewardId);
    if (AdsConfig.pangleEnabled && pangleId.isNotEmpty) {
      if (!_initialized) await _initPangle();
      if (_initialized) {
        try {
          await FlutterUnionad.showRewardVideoAd();
          return;
        } catch (e) {
          debugPrint('激励视频展示失败: $e');
          rethrow;
        }
      }
    }

    throw Exception('未配置可用的激励广告位');
  }

  /// 展示插屏广告。优先 interstitialId，失败/未配置时尝试 interstitialId2。
  Future<void> showInterstitialAd({bool throttled = false}) async {
    if (!AdsConfig.loaded) await init();
    if (throttled && AdsConfig.adBackInsertIntervalSeconds > 0) {
      final last = _lastInterstitialAt;
      if (last != null &&
          DateTime.now().difference(last).inSeconds <
              AdsConfig.adBackInsertIntervalSeconds) {
        return;
      }
    }
    // 配置已加载但 SDK 尚未初始化时，按需补初始化。
    if (AdsConfig.yfEnabled && !_yfInitialized) await _initYf();
    if (AdsConfig.pangleEnabled && !_initialized) await _initPangle();
    if (AdsConfig.adMillEnabled && !_adMillInitialized) await _initAdMill();

    for (final yfId in [
      AdsConfig.slot(AdsConfig.yfInterstitialId),
      AdsConfig.slot(AdsConfig.yfInterstitialId2),
    ]) {
      if (AdsConfig.yfEnabled && yfId.isNotEmpty) {
        try {
          if (!_yfInitialized) await _initYf();
          if (!_yfInitialized) continue;
          _ensureYfAdStream();
          await _yfPlugin.unifiedInterstitialAd(yfId);
          _lastInterstitialAt = DateTime.now();
          return;
        } catch (e) {
          debugPrint('雨枫插屏广告展示失败: $e');
        }
      }
    }
    for (final pangleId in [
      AdsConfig.slot(AdsConfig.pangleInterstitialId),
      AdsConfig.slot(AdsConfig.pangleInterstitialId2),
    ]) {
      if (AdsConfig.pangleEnabled && pangleId.isNotEmpty) {
        try {
          if (!_initialized) await _initPangle();
          if (!_initialized) continue;
          final loaded = await FlutterUnionad.loadFullScreenVideoAdInteraction(
            androidCodeId: pangleId,
            iosCodeId: pangleId,
          );
          if (loaded == true) {
            await FlutterUnionad.showFullScreenVideoAdInteraction();
            _lastInterstitialAt = DateTime.now();
            return;
          }
          debugPrint('穿山甲插屏加载未就绪: $pangleId');
        } catch (e) {
          debugPrint('穿山甲插屏展示失败: $e');
        }
      }
    }
    for (final adMillId in [
      AdsConfig.slot(AdsConfig.adMillInterstitialId),
      AdsConfig.slot(AdsConfig.adMillInterstitialId2),
    ]) {
      if (AdsConfig.adMillEnabled && adMillId.isNotEmpty) {
        try {
          if (!_adMillInitialized) await _initAdMill();
          if (!_adMillInitialized) continue;
          bool handled = false;
          _adMillPlugin.loadInterstitial(
            adMillId,
            onInterstitialAdLoadSuccess: (_) {
              handled = true;
              _adMillPlugin.showInterstitial();
              _lastInterstitialAt = DateTime.now();
            },
            onInterstitialAdLoadError: (code, msg, pid) {
              handled = true;
              debugPrint('Ad-Mill插屏失败: $code $msg');
            },
          );
          // 给回调一点时间；若已触发展示则结束，否则继续尝试下一个广告位/平台。
          await Future.delayed(const Duration(seconds: 2));
          if (handled) return;
        } catch (e) {
          debugPrint('Ad-Mill插屏展示失败: $e');
        }
      }
    }
  }

  /// 信息流广告（NativeExpress）。未配置时返回空组件。
  Widget nativeAdWidget({
    double viewWidth = 360,
    double viewHeight = 200,
    YFExpressCallBack? callBack,
  }) {
    if (isDesktopPlatform) return const SizedBox.shrink();
    return ValueListenableBuilder<int>(
      valueListenable: revision,
      builder: (context, _, __) {
        final yfId = AdsConfig.slot(AdsConfig.yfNativeId);
        if (_yfInitialized && yfId.isNotEmpty) {
          return _yfPlugin.nativeAdVIew(
            viewWidth: viewWidth,
            viewHeight: viewHeight,
            adId: yfId,
            callBack: callBack,
          );
        }
        final adMillId = AdsConfig.slot(AdsConfig.adMillNativeId);
        if (_adMillInitialized && adMillId.isNotEmpty) {
          final channelName =
              'flutter_ads_plugin/feedview_callback_${DateTime.now().millisecondsSinceEpoch}';
          return SizedBox(
            width: viewWidth,
            height: viewHeight,
            child: AndroidView(
              viewType: 'flutter_ads_plugin/feedview',
              creationParams: {'codeId': adMillId, 'channelName': channelName},
              creationParamsCodec: const StandardMessageCodec(),
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  /// 贴片/原生统一广告（NativeUnified）。未配置时返回空组件。
  Widget patchAdWidget({
    double viewWidth = 360,
    double viewHeight = 200,
    YFExpressCallBack? callBack,
  }) {
    if (isDesktopPlatform) return const SizedBox.shrink();
    return ValueListenableBuilder<int>(
      valueListenable: revision,
      builder: (context, _, __) {
        final yfId = AdsConfig.slot(AdsConfig.yfPatchId);
        if (_yfInitialized && yfId.isNotEmpty) {
          return _yfPlugin.nativeUnifiedAdVIew(
            viewWidth: viewWidth,
            viewHeight: viewHeight,
            adId: yfId,
            callBack: callBack,
          );
        }
        final adMillId = AdsConfig.slot(AdsConfig.adMillPatchId);
        if (_adMillInitialized && adMillId.isNotEmpty) {
          final channelName =
              'flutter_ads_plugin/feedview_callback_${DateTime.now().millisecondsSinceEpoch}';
          return SizedBox(
            width: viewWidth,
            height: viewHeight,
            child: AndroidView(
              viewType: 'flutter_ads_plugin/feedview',
              creationParams: {'codeId': adMillId, 'channelName': channelName},
              creationParamsCodec: const StandardMessageCodec(),
            ),
          );
        }
        // 穿山甲无独立贴片组件时回退到 banner/信息流展示位
        final pangleId = AdsConfig.slot(AdsConfig.panglePatchId);
        if (_initialized && pangleId.isNotEmpty) {
          return SizedBox(
            width: viewWidth,
            height: viewHeight,
            child: FlutterUnionad.bannerAdView(
              androidCodeId: pangleId,
              iosCodeId: pangleId,
              expressViewWidth: viewWidth,
              expressViewHeight: viewHeight,
              expressAdNum: 1,
              expressTime: 30,
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  /// Draw短视频广告位（优先穿山甲DrawFeed，兜底信息流/贴片）。
  Widget drawAdWidget({double width = 360, double height = 220}) {
    if (isDesktopPlatform) return const SizedBox.shrink();
    return ValueListenableBuilder<int>(
      valueListenable: revision,
      builder: (context, _, __) {
        final pangleId = AdsConfig.slot(AdsConfig.pangleDrawId);
        if (_initialized && pangleId.isNotEmpty) {
          return SizedBox(
            width: width,
            height: height,
            child: FlutterUnionad.drawFeedAdView(
              androidCodeId: pangleId,
              iosCodeId: pangleId,
              expressViewWidth: width,
              expressViewHeight: height,
            ),
          );
        }
        final yfId = AdsConfig.slot(AdsConfig.yfDrawId);
        if (_yfInitialized && yfId.isNotEmpty) {
          return _yfPlugin.nativeUnifiedAdVIew(
            viewWidth: width,
            viewHeight: height,
            adId: yfId,
          );
        }
        final adMillId = AdsConfig.slot(AdsConfig.adMillDrawId);
        if (_adMillInitialized && adMillId.isNotEmpty) {
          final channelName =
              'flutter_ads_plugin/feedview_callback_${DateTime.now().millisecondsSinceEpoch}';
          return SizedBox(
            width: width,
            height: height,
            child: AndroidView(
              viewType: 'flutter_ads_plugin/feedview',
              creationParams: {'codeId': adMillId, 'channelName': channelName},
              creationParamsCodec: const StandardMessageCodec(),
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  /// 短视频内容广告位（ksContentId），无原生专用组件时兜底到信息流/原生。
  Widget contentAdWidget({double width = 360, double height = 220}) {
    if (isDesktopPlatform) return const SizedBox.shrink();
    return ValueListenableBuilder<int>(
      valueListenable: revision,
      builder: (context, _, __) {
        final yfId = AdsConfig.slot(AdsConfig.yfKsContentId);
        if (_yfInitialized && yfId.isNotEmpty) {
          return _yfPlugin.nativeUnifiedAdVIew(
            viewWidth: width,
            viewHeight: height,
            adId: yfId,
          );
        }
        final adMillId = AdsConfig.slot(AdsConfig.adMillKsContentId);
        if (_adMillInitialized && adMillId.isNotEmpty) {
          final channelName =
              'flutter_ads_plugin/feedview_callback_${DateTime.now().millisecondsSinceEpoch}';
          return SizedBox(
            width: width,
            height: height,
            child: AndroidView(
              viewType: 'flutter_ads_plugin/feedview',
              creationParams: {'codeId': adMillId, 'channelName': channelName},
              creationParamsCodec: const StandardMessageCodec(),
            ),
          );
        }
        final pangleId = AdsConfig.slot(AdsConfig.pangleKsContentId);
        if (_initialized && pangleId.isNotEmpty) {
          return SizedBox(
            width: width,
            height: height,
            child: FlutterUnionad.drawFeedAdView(
              androidCodeId: pangleId,
              iosCodeId: pangleId,
              expressViewWidth: width,
              expressViewHeight: height,
            ),
          );
        }
        return nativeAdWidget(viewWidth: width, viewHeight: height);
      },
    );
  }

  YFPlugin get yfPlugin => _yfPlugin;
}

class _CollapsibleAd extends StatefulWidget {
  const _CollapsibleAd({
    required this.builder,
    required this.width,
    required this.height,
    this.margin = EdgeInsets.zero,
  });

  final Widget Function(VoidCallback onShow, VoidCallback onHide) builder;
  final double width;
  final double height;
  final EdgeInsetsGeometry margin;

  @override
  State<_CollapsibleAd> createState() => _CollapsibleAdState();
}

class _CollapsibleAdState extends State<_CollapsibleAd> {
  bool _hidden = false;

  void _show() {}

  void _hide() {
    if (!mounted || _hidden) return;
    setState(() => _hidden = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    return Center(
      child: Container(
        margin: widget.margin,
        width: widget.width,
        height: widget.height,
        alignment: Alignment.center,
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: widget.builder(_show, _hide),
        ),
      ),
    );
  }
}

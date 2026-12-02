import 'package:flutter/material.dart';
import 'package:flutter_unionad/flutter_unionad.dart';
import 'package:idsfun/mobile/reference/ads/ads_config.dart';
import 'package:idsfun/mobile/reference/utils/platform_support.dart';
import 'package:idsfun/mobile/core/api/mobile_api.dart';

/// 广告管理器。
///
/// 广告位 ID 不再硬编码，统一来自后台「第三方广告」配置：
/// `/v1/advert/config` -> AdsConfig。未配置或未开启时不展示任何广告。
class AdsManager {
  static final AdsManager _instance = AdsManager._internal();
  factory AdsManager() => instance;
  static final AdsManager instance = _instance;
  AdsManager._internal();

  bool _initialized = false;
  bool get initialized => _initialized;

  /// 配置加载/SDK 注册完成后翻转，驱动广告位重建。
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  bool get enableBanner => !isDesktopPlatform && AdsConfig.pangleEnabled;
  bool get enableReward => !isDesktopPlatform && AdsConfig.pangleEnabled;
  bool get enableSplash => !isDesktopPlatform && AdsConfig.pangleEnabled;

  /// 拉取广告配置并注册穿山甲 SDK。任何失败都不影响 APP 启动。
  Future<void> init() async {
    if (isDesktopPlatform) {
      debugPrint('桌面端跳过穿山甲广告 SDK');
      return;
    }
    try {
      final data = await MobileApi.instance.getLegacy('/v1/advert/config');
      final configs = data is Map && data['list'] is List ? data['list'] : data;
      AdsConfig.apply(configs);
    } catch (e) {
      debugPrint('加载广告配置失败: $e');
    }
    revision.value++;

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

  /// 首页/详情页横幅广告位。未配置时返回空组件，不影响布局。
  Widget bannerAdWidget() {
    final id = AdsConfig.slot(AdsConfig.pangleBannerId);
    if (!_initialized || id.isEmpty) return const SizedBox.shrink();
    return FlutterUnionad.bannerAdView(
      androidCodeId: id,
      iosCodeId: id,
      expressViewWidth: 600,
      expressViewHeight: 200,
      callBack: FlutterUnionadBannerCallBack(
        onFail: (error) => debugPrint('banner广告加载失败: $error'),
      ),
    );
  }

  /// 预加载激励视频（如下载/解锁场景可复用）。
  Future<void> loadRewardAd() async {
    final id = AdsConfig.slot(AdsConfig.pangleRewardId);
    if (!_initialized || id.isEmpty) return;
    try {
      await FlutterUnionad.loadRewardVideoAd(
        androidCodeId: id,
        iosCodeId: id,
        rewardName: '奖励',
        rewardAmount: 1,
        userID: '',
      );
    } catch (e) {
      debugPrint('激励视频预加载失败: $e');
    }
  }

  /// 展示激励视频；未配置时直接返回，调用方不应发放奖励。
  Future<void> showRewardAd() async {
    final id = AdsConfig.slot(AdsConfig.pangleRewardId);
    if (!_initialized || id.isEmpty) return;
    try {
      await FlutterUnionad.showRewardVideoAd();
    } catch (e) {
      debugPrint('激励视频展示失败: $e');
    }
  }
}

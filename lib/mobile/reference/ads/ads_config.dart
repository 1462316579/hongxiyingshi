/// APP 广告位配置。
///
/// 数据来自后台「第三方广告」配置，经 `/v1/advert/config` 下发。
/// sdkId: 1=gromore 2=穿山甲(chuanshanjia) 3=优量汇 4=雨枫(yufeng)。
/// 后台约定：广告位 ID 留空或填 "1" 表示不开启该广告位。
class AdsConfig {
  AdsConfig._();

  /// 穿山甲 —— 对应 flutter_unionad SDK。
  static bool pangleEnabled = false;
  static String pangleAppId = '';
  static String pangleSplashId = '';
  static String pangleBannerId = '';
  static String pangleNativeId = '';
  static String pangleRewardId = '';
  static String pangleInterstitialId = '';
  static String pangleInterstitialId2 = '';
  static String pangleDrawId = '';
  static String panglePatchId = '';
  static String pangleKsContentId = '';

  /// 雨枫/Adarea —— 对应 yf_plugin SDK（sdk_id=4）。
  static bool yfEnabled = false;
  static String yfAppId = '';
  static String yfSplashId = '';
  static String yfBannerId = '';
  static String yfNativeId = '';
  static String yfInterstitialId = '';
  static String yfInterstitialId2 = '';
  static String yfRewardId = '';
  static String yfDrawId = '';
  static String yfPatchId = '';
  static String yfKsContentId = '';

  /// Ad-Mill/HJ 聚合 —— 对应 flutter_ads_plugin SDK（sdk_id=5）。
  static bool adMillEnabled = false;
  static String adMillAppId = '';
  static String adMillSplashId = '';
  static String adMillBannerId = '';
  static String adMillNativeId = '';
  static String adMillInterstitialId = '';
  static String adMillInterstitialId2 = '';
  static String adMillRewardId = '';
  static String adMillDrawId = '';
  static String adMillPatchId = '';
  static String adMillKsContentId = '';

  // 广告开关/策略（来自后端广告配置）
  static bool adSplashEnabled = true;
  static bool adHomeInsertEnabled = false;
  static bool adMineBannerEnabled = true;
  static bool adDetailBannerEnabled = true;
  static bool adSearchBannerEnabled = true;
  static int adBackInsertIntervalSeconds = 0;
  static int adDetailRewardIntervalSeconds = -1;
  static int adDetailInsertTimes = 0;
  static int adDownloadRewardIntervalSeconds = -1;
  static int adCuigengRewardIntervalSeconds = -1;
  static int adWatchRewardPoints = 0;
  static int adWatchRewardTimes = 0;
  static int adWatchRewardVipDays = 0;
  static int adWatchRewardNoadMinutes = 0;
  static int adWatchRewardVipMinutes = 0;
  static int userNoadEndTime = 0; // unix seconds, per-user
  static int userVipEndTime = 0; // unix seconds, per-user
  static int userGroupId = 0;
  static bool memberMode = false;
  static int vodPointsType = 0; // 0=按集 1=按部
  static int artPointsType = 0;
  static int mangaPointsType = 0;
  static int dramaPointsType = 0;

  static bool get noAdActive {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (userNoadEndTime > nowSec) return true;
    if (userVipEndTime > nowSec) return true;
    // 永久/无到期时间的 VIP 组（group_id>1）也视为免广告
    if (userGroupId > 1 && userVipEndTime <= 0) return true;
    return false;
  }

  // 阅读插页广告（小说/漫画）
  static int adNovelChapterInterval = 3; // 每N章触发一次待展示
  static int adComicChapterInterval = 3;
  static int adReadMinIntervalSeconds = 40; // 最短展示间隔
  static int adReadMaxPerSession = 0; // 0=不限制
  // 首页/详情/播放器
  static int adHomeFeedNativeInterval = 6; // 首页信息流每N个模块插入原生卡
  static bool adPlayerPauseAdEnabled = true;
  static bool adDetailDownloadRewardEnabled = true;

  static bool _loaded = false;
  static bool get loaded => _loaded;

  /// 把后端返回的广告位列表应用到静态配置。
  static void apply(List<dynamic> configs) {
    for (final item in configs) {
      if (item is! Map) continue;
      final sdkId = item['sdk_id']?.toString();
      if (sdkId != '2' && sdkId != '4' && sdkId != '5') continue;

      String raw(String key) => item[key]?.toString().trim() ?? '';
      final enabled =
          item['enabled'] == true || item['enabled']?.toString() == '1';
      final appId = raw('app_id');

      if (sdkId == '2') {
        pangleEnabled = enabled && appId.isNotEmpty;
        pangleAppId = appId;
        pangleSplashId = raw('splash_id');
        pangleBannerId = raw('banner_id');
        pangleNativeId = raw('native_id');
        pangleRewardId = raw('reward_id');
        pangleInterstitialId = raw('interstitial_id');
        pangleInterstitialId2 = raw('interstitial_id2');
        pangleDrawId = raw('draw_id');
        panglePatchId = raw('patch_id');
        pangleKsContentId = raw('ks_content_id');
      } else if (sdkId == '4') {
        yfEnabled = enabled && appId.isNotEmpty;
        yfAppId = appId;
        yfSplashId = raw('splash_id');
        yfBannerId = raw('banner_id');
        yfNativeId = raw('native_id');
        yfInterstitialId = raw('interstitial_id');
        yfInterstitialId2 = raw('interstitial_id2');
        yfRewardId = raw('reward_id');
        yfDrawId = raw('draw_id');
        yfPatchId = raw('patch_id');
        yfKsContentId = raw('ks_content_id');
      } else if (sdkId == '5') {
        adMillEnabled = enabled && appId.isNotEmpty;
        adMillAppId = appId;
        adMillSplashId = raw('splash_id');
        adMillBannerId = raw('banner_id');
        adMillNativeId = raw('native_id');
        adMillInterstitialId = raw('interstitial_id');
        adMillInterstitialId2 = raw('interstitial_id2');
        adMillRewardId = raw('reward_id');
        adMillDrawId = raw('draw_id');
        adMillPatchId = raw('patch_id');
        adMillKsContentId = raw('ks_content_id');
      }
    }
    _loaded = true;
  }

  /// 应用后端广告开关/策略配置（/v1/advert/config.config）。
  static void applyConfig(Map<dynamic, dynamic> cfg) {
    bool b(String k, bool def) {
      final v = cfg[k]?.toString().trim();
      if (v == null || v.isEmpty) return def;
      return v == '1' || v.toLowerCase() == 'true';
    }

    int i(String k, int def) =>
        int.tryParse(cfg[k]?.toString().trim() ?? '') ?? def;

    adSplashEnabled = b('ad_splash_status', adSplashEnabled);
    adHomeInsertEnabled = b('ad_home_page_insert_status', adHomeInsertEnabled);
    adMineBannerEnabled = b('ad_mine_page_banner_status', adMineBannerEnabled);
    adDetailBannerEnabled = b(
      'ad_detail_page_banner_status',
      adDetailBannerEnabled,
    );
    adSearchBannerEnabled = b(
      'ad_search_page_banner_status',
      adSearchBannerEnabled,
    );
    adBackInsertIntervalSeconds = i(
      'ad_back_insert_interval_time',
      adBackInsertIntervalSeconds,
    );
    adDetailRewardIntervalSeconds = i(
      'ad_detail_page_reward_interval_time',
      adDetailRewardIntervalSeconds,
    );
    adDetailInsertTimes = i('ad_detail_page_insert_times', adDetailInsertTimes);
    adDownloadRewardIntervalSeconds = i(
      'ad_detail_page_download_reward_interval_time',
      adDownloadRewardIntervalSeconds,
    );
    adCuigengRewardIntervalSeconds = i(
      'ad_detail_page_cuigeng_reward_interval_time',
      adCuigengRewardIntervalSeconds,
    );
    adWatchRewardPoints = i('ad_watch_reward_points', adWatchRewardPoints);
    adWatchRewardTimes = i('ad_watch_reward_times', adWatchRewardTimes);
    adWatchRewardVipDays = i('ad_watch_reward_vip_days', adWatchRewardVipDays);
    adWatchRewardVipMinutes = i(
      'ad_watch_reward_vip_minutes',
      adWatchRewardVipMinutes,
    );
    adWatchRewardNoadMinutes = i(
      'ad_watch_reward_noad_minutes',
      adWatchRewardNoadMinutes,
    );
    memberMode = b('member_mode', memberMode);
    vodPointsType = i('vod_points_type', vodPointsType);
    artPointsType = i('art_points_type', artPointsType);
    mangaPointsType = i('manga_points_type', mangaPointsType);
    dramaPointsType = i('drama_points_type', dramaPointsType);
    adNovelChapterInterval = i(
      'ad_novel_chapter_interval',
      adNovelChapterInterval,
    );
    adComicChapterInterval = i(
      'ad_comic_chapter_interval',
      adComicChapterInterval,
    );
    adReadMinIntervalSeconds = i(
      'ad_read_min_interval_seconds',
      adReadMinIntervalSeconds,
    );
    adReadMaxPerSession = i('ad_read_max_per_session', adReadMaxPerSession);
    adHomeFeedNativeInterval = i(
      'ad_home_feed_native_interval',
      adHomeFeedNativeInterval,
    );
    adPlayerPauseAdEnabled = b(
      'ad_player_pause_ad_status',
      adPlayerPauseAdEnabled,
    );
    adDetailDownloadRewardEnabled = b(
      'ad_detail_download_reward_status',
      adDetailDownloadRewardEnabled,
    );
    // 安全下限：避免配置过低导致高频打扰
    if (adNovelChapterInterval < 1) adNovelChapterInterval = 1;
    if (adComicChapterInterval < 1) adComicChapterInterval = 1;
    if (adReadMinIntervalSeconds < 40) adReadMinIntervalSeconds = 40;
    if (adReadMaxPerSession < 0) adReadMaxPerSession = 0;
    if (adHomeFeedNativeInterval < 1) adHomeFeedNativeInterval = 1;
  }

  /// 后台用 "1" 占位表示不启用，这里统一过滤掉。
  static String slot(String id) => (id.isEmpty || id == '1') ? '' : id;
}

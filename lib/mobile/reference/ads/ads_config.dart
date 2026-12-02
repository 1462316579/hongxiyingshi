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
  static String pangleAppKey = '';
  static String pangleSplashId = '';
  static String pangleBannerId = '';
  static String pangleNativeId = '';
  static String pangleRewardId = '';
  static String pangleInterstitialId = '';
  static String pangleDrawId = '';

  /// 雨枫 —— 对应 Android 原生 com.ovofun/yf_ad 通道。
  static bool yfEnabled = false;
  static String yfAppId = '';
  static String yfAppKey = '';
  static String yfSplashId = '';
  static String yfBannerId = '';
  static String yfRewardId = '';
  static String yfInterstitialId = '';
  static String yfDrawId = '';

  static bool _loaded = false;
  static bool get loaded => _loaded;

  /// 把后端返回的广告位列表应用到静态配置。
  static void apply(List<dynamic> configs) {
    for (final item in configs) {
      if (item is! Map) continue;
      final sdkId = item['sdk_id']?.toString();
      if (sdkId != '2' && sdkId != '4') continue;

      String raw(String key) => item[key]?.toString().trim() ?? '';
      final enabled = item['enabled'] == true || item['enabled']?.toString() == '1';
      final appId = raw('app_id');

      if (sdkId == '2') {
        pangleEnabled = enabled && appId.isNotEmpty;
        pangleAppId = appId;
        pangleAppKey = raw('app_key');
        pangleSplashId = raw('splash_id');
        pangleBannerId = raw('banner_id');
        pangleNativeId = raw('native_id');
        pangleRewardId = raw('reward_id');
        pangleInterstitialId = raw('interstitial_id');
        pangleDrawId = raw('draw_id');
      } else {
        yfEnabled = enabled && appId.isNotEmpty;
        yfAppId = appId;
        yfAppKey = raw('app_key');
        yfSplashId = raw('splash_id');
        yfBannerId = raw('banner_id');
        yfRewardId = raw('reward_id');
        yfInterstitialId = raw('interstitial_id');
        yfDrawId = raw('draw_id');
      }
    }
    _loaded = true;
  }

  /// 后台用 "1" 占位表示不启用，这里统一过滤掉。
  static String slot(String id) => (id.isEmpty || id == '1') ? '' : id;
}

/// 移动端全局配置。
///
/// 后端为 `maccms-go`，APP 接口统一挂在 `/api/v1/*` 下；
/// 可在构建时通过
/// `flutter build apk --dart-define=API_BASE_URL=https://your-host/api`
/// 覆盖默认地址，也可以在 App 内「我的 → 设置 → 接口地址」中修改。
class AppConfig {
  const AppConfig._();

  static const String appName = '宏曦影视';
  static const String appVersion = '1.0.0';

  /// 默认接口地址（与 maccms-app 保持一致）。
  static const String defaultApiBase = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://154.37.212.194:2005/api',
  );

  /// 页面分页大小。
  static const int pageSize = 18;

  /// 视频模块 mid，与后端 appContentMid 约定一致。
  static const int videoMid = 1;
  static const int novelMid = 2;
  static const int comicMid = 12;
  static const int dramaMid = 13;
}

import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api/api_client.dart';
import 'api/mobile_api.dart';
import '../reference/ads/ads_config.dart';
import 'app_storage.dart';
import 'models/app_user.dart';
import '../reference/models/user_model.dart';

/// 全局登录态。页面通过 `AnimatedBuilder(animation: Session.instance)` 监听。
class Session extends ChangeNotifier {
  Session._();

  static final Session instance = Session._();

  AppUser? _user;
  String? _token;
  bool _restored = false;

  static final Completer<void> _initCompleter = Completer<void>();
  static Future<void> get initReady => _initCompleter.future;

  AppUser? get user => _user;
  String? get token => _token;
  bool get isLoggedIn => _user != null && _token != null && _token!.isNotEmpty;
  bool get restored => _restored;

  MobileApi get _api => MobileApi.instance;

  Future<void> init() async {
    await AppStorage.instance.init();
    _token = AppStorage.instance.token;
    _api.setToken(_token);

    final raw = AppStorage.instance.userJson;
    if (raw != null && raw.isNotEmpty) {
      try {
        _user = AppUser.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map),
        );
      } catch (_) {
        _user = null;
      }
    }
    _restored = true;
    notifyListeners();

    if (isLoggedIn) {
      // 启动时校验用户：存在则保持登录；不存在/失效则清理登录态，直接显示登录。
      try {
        await refreshProfile();
      } catch (e) {
        if (e is ApiException && e.needLogin) {
          await logout();
        }
        // 网络异常等不影响本地已保存登录态
      }
    }
    if (!_initCompleter.isCompleted) {
      _initCompleter.complete();
    }
  }

  Future<void> login(String username, String password) async {
    final result = await _api.login(username, password);
    _token = result.token;
    _user = result.user;
    _api.setToken(_token);
    await AppStorage.instance.setToken(_token);
    await AppStorage.instance.setUserJson(jsonEncode(_user!.toJson()));
    notifyListeners();
    unawaited(UserStore().flushPendingHistorySync());
    unawaited(UserStore().syncWatchHistoryFromServer());
    unawaited(UserStore().startHistorySyncStream());
  }

  /// Restore a legacy page's user payload into the app-wide session.
  Future<void> loginFromLegacy(String token, AppUser user) async {
    _token = token;
    _user = user;
    _api.setToken(token);
    await AppStorage.instance.setToken(token);
    await AppStorage.instance.setUserJson(jsonEncode(user.toJson()));
    notifyListeners();
    UserStore().onAuthChanged();
    unawaited(UserStore().flushPendingHistorySync());
    unawaited(UserStore().syncWatchHistoryFromServer());
    unawaited(UserStore().startHistorySyncStream());
  }

  Future<void> updateUserFromLegacy(AppUser user) async {
    _user = user;
    _token ??= AppStorage.instance.token;
    if (_token == null || _token!.isEmpty) return;
    _api.setToken(_token);
    await AppStorage.instance.setToken(_token);
    await AppStorage.instance.setUserJson(jsonEncode(user.toJson()));
    notifyListeners();
  }

  Future<void> setLegacyToken(String token) async {
    _token = token;
    _api.setToken(token);
    await AppStorage.instance.setToken(token);
    if (_user != null) {
      await AppStorage.instance.setUserJson(jsonEncode(_user!.toJson()));
    }
    notifyListeners();
    UserStore().onAuthChanged();
  }

  /// 注册成功后自动登录。
  Future<void> register({
    required String username,
    required String password,
    String? nickname,
    String? email,
    String? phone,
    String? code,
    String? inviteCode,
  }) async {
    await _api.register(
      username: username,
      password: password,
      nickname: nickname,
      email: email,
      phone: phone,
      code: code,
      inviteCode: inviteCode,
    );
    await login(username, password);
  }

  /// 上传头像并刷新本地 user。
  Future<void> updateAvatar(List<int> bytes, String filename) async {
    final url = await _api.uploadAvatar(bytes, filename);
    if (url.isEmpty) throw ApiException('头像上传失败');
    final resolved = _api.resolveServerUrl(url);
    if (_user != null) {
      _user = _user!.copyWith(avatar: resolved.isNotEmpty ? resolved : url);
      await AppStorage.instance.setUserJson(jsonEncode(_user!.toJson()));
      notifyListeners();
    }
    // 同步服务器资料中的 avatar 字段
    try {
      await _api.updateProfile(nickname: null, qq: null);
      await refreshProfile();
    } catch (_) {}
  }

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await _api.changePassword(
      oldPassword: oldPassword,
      newPassword: newPassword,
    );
  }

  Future<void> refreshProfile() async {
    if (_token == null || _token!.isEmpty) return;
    final fresh = await _api.fetchProfile();
    var avatar = fresh.avatar;
    if (avatar.isEmpty) {
      try {
        avatar = await _api.fetchAvatar();
      } catch (_) {}
    } else {
      // 头像以后端头像接口为准（兼容 GIF/相对路径更新）
      try {
        final apiAvatar = await _api.fetchAvatar();
        if (apiAvatar.isNotEmpty) avatar = apiAvatar;
      } catch (_) {}
    }
    final resolvedAvatar = avatar.isNotEmpty
        ? _api.resolveServerUrl(avatar)
        : avatar;
    _user = _user == null
        ? fresh.copyWith(
            avatar: resolvedAvatar.isNotEmpty ? resolvedAvatar : avatar,
          )
        : fresh.copyWith(
            nickname: fresh.nickname.isEmpty ? _user!.nickname : fresh.nickname,
            avatar: resolvedAvatar.isNotEmpty
                ? resolvedAvatar
                : (avatar.isNotEmpty ? avatar : _user!.avatar),
          );
    await AppStorage.instance.setUserJson(jsonEncode(_user!.toJson()));
    notifyListeners();
  }

  Future<void> updateProfile({
    String? nickname,
    String? qq,
    String? email,
    String? phone,
  }) async {
    final updated = await _api.updateProfile(
      nickname: nickname,
      qq: qq,
      email: email,
      phone: phone,
    );
    _user = updated;
    await AppStorage.instance.setUserJson(jsonEncode(_user!.toJson()));
    notifyListeners();
  }

  Future<String> updateBaseUrl(String value) async {
    await AppStorage.instance.setApiBase(value);
    final normalized = AppStorage.instance.apiBase;
    ApiClient.instance.setBaseUrl(normalized);
    notifyListeners();
    return normalized;
  }

  String get apiBase => AppStorage.instance.apiBase;

  Future<void> logout() async {
    _token = null;
    _user = null;
    _api.setToken(null);
    await AppStorage.instance.clearSession();
    // 清理广告免广告状态（避免切换账号后残留）
    try {
      // lazy import via global state
      AdsConfig.userNoadEndTime = 0;
      AdsConfig.userVipEndTime = 0;
      AdsConfig.userGroupId = 0;
    } catch (_) {}
    notifyListeners();
    UserStore().stopHistorySyncStream();
    UserStore().onAuthChanged();
  }
}

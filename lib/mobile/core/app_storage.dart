import 'package:shared_preferences/shared_preferences.dart';

import 'app_config.dart';

/// 轻量本地存储：登录态、接口地址、播放偏好。
class AppStorage {
  AppStorage._();

  static final AppStorage instance = AppStorage._();

  static const _kToken = 'idsfun.token';
  static const _kUser = 'idsfun.user';
  static const _kApiBase = 'idsfun.api_base';
  static const _kPlayRate = 'idsfun.play_rate';
  static const _kVodParse = 'idsfun.parse.vod';
  static const _kDramaParse = 'idsfun.parse.drama';
  static const _kNovelParse = 'idsfun.parse.novel';
  static const _kMangaParse = 'idsfun.parse.manga';
  static const _kSearchHistoryPrefix = 'idsfun.search_history.';

  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  SharedPreferences get _store {
    final prefs = _prefs;
    if (prefs == null) {
      throw StateError('AppStorage 尚未初始化，请先调用 AppStorage.instance.init()');
    }
    return prefs;
  }

  /// 尚未初始化（冷启动）时安全降级，避免 ApiClient 构造等路径在
  /// Session.init() 完成前访问导致同步异常，使广告配置请求从未发出。
  String? _tryGetString(String key) {
    try {
      return _store.getString(key);
    } catch (_) {
      return null;
    }
  }

  List<String>? _tryGetStringList(String key) {
    try {
      return _store.getStringList(key);
    } catch (_) {
      return null;
    }
  }

  String? get token => _tryGetString(_kToken);

  Future<void> setToken(String? token) async {
    if (token == null || token.isEmpty) {
      await _store.remove(_kToken);
    } else {
      await _store.setString(_kToken, token);
    }
  }

  String? get userJson => _tryGetString(_kUser);

  Future<void> setUserJson(String? json) async {
    if (json == null || json.isEmpty) {
      await _store.remove(_kUser);
    } else {
      await _store.setString(_kUser, json);
    }
  }

  String get apiBase {
    final value = _tryGetString(_kApiBase);
    if (value == null || value.trim().isEmpty) return AppConfig.defaultApiBase;
    return value.trim();
  }

  Future<void> setApiBase(String value) async {
    final normalized = value.trim().replaceAll(RegExp(r'/+$'), '');
    if (normalized.isEmpty) {
      await _store.remove(_kApiBase);
    } else {
      await _store.setString(_kApiBase, normalized);
    }
  }

  double get playRate => _store.getDouble(_kPlayRate) ?? 1.0;

  Future<void> setPlayRate(double rate) async {
    await _store.setDouble(_kPlayRate, rate);
  }

  bool get vodParseEnabled => _store.getBool(_kVodParse) ?? false;
  bool get dramaParseEnabled => _store.getBool(_kDramaParse) ?? false;
  bool get novelParseEnabled => _store.getBool(_kNovelParse) ?? false;
  bool get mangaParseEnabled => _store.getBool(_kMangaParse) ?? false;

  /// 搜索历史：按模块隔离，最多保留 12 条，最新在前。
  List<String> searchHistory({String scope = 'vod'}) {
    return _tryGetStringList('$_kSearchHistoryPrefix$scope') ?? const [];
  }

  Future<void> addSearchHistory(String keyword, {String scope = 'vod'}) async {
    final value = keyword.trim();
    if (value.isEmpty) return;
    final history = searchHistory(scope: scope).where((item) => item != value).toList();
    history.insert(0, value);
    if (history.length > 12) history.removeRange(12, history.length);
    await _store.setStringList('$_kSearchHistoryPrefix$scope', history);
  }

  Future<void> clearSearchHistory({String scope = 'vod'}) async {
    await _store.remove('$_kSearchHistoryPrefix$scope');
  }

  Future<void> setParseEnabled({
    required bool vod,
    required bool drama,
    required bool novel,
    required bool manga,
  }) async {
    await _store.setBool(_kVodParse, vod);
    await _store.setBool(_kDramaParse, drama);
    await _store.setBool(_kNovelParse, novel);
    await _store.setBool(_kMangaParse, manga);
  }

  Future<void> clearSession() async {
    await _store.remove(_kToken);
    await _store.remove(_kUser);
  }
}

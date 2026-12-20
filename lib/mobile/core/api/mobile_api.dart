import 'dart:convert';

import 'package:dio/dio.dart';

import '../app_config.dart';
import '../models/app_user.dart';
import '../../reference/ads/ads_config.dart';
import '../models/content_models.dart';
import '../models/json_utils.dart';
import '../session.dart';
import '../models/paged.dart';
import '../models/video.dart';
import 'api_client.dart';

class LoginResult {
  const LoginResult({required this.token, required this.user});

  final String token;
  final AppUser user;
}

class ResolvedPlay {
  const ResolvedPlay({
    this.url = '',
    this.sniff = false,
    this.sniffUrl = '',
    this.conditions = const <String, String>{},
    this.exclude = '',
    this.headers = const <String, String>{},
    this.content = '',
  });
  final String url;
  final bool sniff;
  final String sniffUrl;
  final Map<String, String> conditions;
  final String exclude;
  final Map<String, String> headers;
  final String content;
}

/// 一起看解析结果缓存：除直链外还必须携带复用该地址所需的请求头。
class WatchResolvedPlayCache {
  const WatchResolvedPlayCache({
    this.url = '',
    this.headers = const <String, String>{},
  });

  final String url;
  final Map<String, String> headers;

  bool get isValid => url.startsWith('http://') || url.startsWith('https://');
}

/// 面向业务层封装的 maccms-go APP 接口。
class MobileApi {
  MobileApi._();

  static final MobileApi instance = MobileApi._();

  ApiClient get _client => ApiClient.instance;
  String get baseUrl => _client.baseUrl;

  String imageUrl(String? raw, {bool proxy = false}) =>
      _client.imageUrl(raw, proxy: proxy);

  void setToken(String? token) => _client.setToken(token);

  // ---------------------------------------------------------------- 首页

  Future<Map<String, dynamic>> fetchBootstrap({int? mid}) async {
    final data = await _client.get(
      '/v1/bootstrap',
      query: {if (mid != null) 'mid': mid},
    );
    return asMap(data);
  }

  Future<List<BannerItem>> fetchBanners({int limit = 8}) async {
    final data = await _client.get('/v1/banners', query: {'limit': limit});
    final items = BannerItem.listFrom(data);
    if (items.isNotEmpty) return items;
    // 兜底：部分部署/数据情况下 /v1/banners 为空时，从分类列表里取推荐9
    try {
      final raw = await _client.get(
        '/v1/classify',
        query: {'type_id': 0, 'page': 1, 'limit': 50},
      );
      final list = asList(raw);
      final fallback = <BannerItem>[];
      for (final e in list) {
        final m = asMap(e);
        if (asInt(m['vod_level']) == 9) {
          fallback.add(BannerItem.fromJson(m));
          if (fallback.length >= limit) break;
        }
      }
      if (fallback.isNotEmpty) return fallback;
    } catch (_) {}
    return items;
  }

  Future<List<VideoItem>> fetchHot({int limit = 20}) async {
    final data = await _client.get('/v1/hotvedios', query: {'limit': limit});
    return VideoItem.listFrom(data);
  }

  Future<List<String>> fetchSearchHotWords({int mid = 1}) async {
    final data = await _client.get('/v1/search_hot', query: {'mid': mid});
    final list = asList(data);
    return list
        .map((e) => asString(e))
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchSearchHotItems({
    int mid = 1,
    int limit = 20,
  }) async {
    final data = await _client.get(
      '/v1/search_hot',
      query: {'mid': mid, 'limit': limit},
    );
    return asList(data)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  Future<List<VideoItem>> fetchLatest({int limit = 12}) async {
    final data = await _client.get(
      '/v1/classify',
      query: {'type_id': 0, 'page': 1, 'limit': limit},
    );
    return VideoItem.listFrom(asMap(data)['list']);
  }

  // ---------------------------------------------------------------- 分类

  static final Map<int, List<CategoryItem>> _typesCache = {};

  Future<List<CategoryItem>> fetchTypes({
    int mid = AppConfig.videoMid,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = _typesCache[mid];
      if (cached != null) return cached;
    }
    final data = await _client.get('/v1/types', query: {'type_mid': mid});
    final list = CategoryItem.listFrom(data);
    _typesCache[mid] = list;
    return list;
  }

  Future<String> resolveReaderUrl(
    String sourceCode,
    String rawUrl, {
    int mid = 2,
    bool needsParse = false,
  }) async {
    final code = sourceCode.trim();
    // 解析状态关闭：直连。
    if (!needsParse) return rawUrl;
    if (code.toLowerCase() == 'direct') return rawUrl;
    try {
      final parsed = await _client.get(
        '/v1/parse',
        query: {'url': rawUrl, if (code.isNotEmpty) 'from': code, 'mid': mid},
      );
      final map = asMap(parsed);
      final content = asString(map['content']).trim();
      if (content.isNotEmpty) return content;
      final result = asString(map['url']);
      if (result.isNotEmpty) return result;
    } on ApiException {
      // 解析失败时回退到原始地址，交给阅读器直接抓取/解析
      return rawUrl;
    } catch (_) {}
    return rawUrl;
  }

  Future<String> resolveNovelChapterUrl(String sourceCode, String rawUrl) =>
      resolveReaderUrl(sourceCode, rawUrl, mid: AppConfig.novelMid);

  Future<String> resolveComicChapterUrl(String sourceCode, String rawUrl) =>
      resolveReaderUrl(sourceCode, rawUrl, mid: AppConfig.comicMid);

  String resolveServerUrl(String? raw) => _client.resolveUrl(raw);

  Future<Paged<VideoItem>> fetchClassify({
    required int typeId,
    int page = 1,
    int limit = AppConfig.pageSize,
  }) async {
    final data = await _client.get(
      '/v1/classify',
      query: {'type_id': typeId, 'page': page, 'limit': limit},
    );
    return Paged<VideoItem>.fromJson(data, VideoItem.fromJson);
  }

  /// 带筛选条件的分类列表（年份 / 地区 / 语言 / 扩展分类 / 排序）。
  Future<Paged<VideoItem>> fetchClassifyFiltered({
    required int typeId,
    int page = 1,
    int limit = AppConfig.pageSize,
    String area = '',
    String year = '',
    String lang = '',
    String className = '',
    String sort = '',
  }) async {
    final data = await _client.get(
      '/v1/vod_extend_list',
      query: {
        'type_id': typeId,
        'page': page,
        'limit': limit,
        if (area.isNotEmpty) 'area': area,
        if (year.isNotEmpty) 'year': year,
        if (lang.isNotEmpty) 'lang': lang,
        if (className.isNotEmpty) 'class': className,
        if (sort.isNotEmpty) 'sort': sort,
      },
    );
    return Paged<VideoItem>.fromJson(data, VideoItem.fromJson);
  }

  // ---------------------------------------------------------------- 搜索

  Future<Paged<VideoItem>> search(
    String keyword, {
    int page = 1,
    int limit = AppConfig.pageSize,
  }) async {
    final data = await _client.get(
      '/v1/search',
      query: {'keyword': keyword, 'page': page, 'limit': limit},
    );
    return Paged<VideoItem>.fromJson(data, VideoItem.fromJson);
  }

  // ---------------------------------------------------------------- 详情

  Future<VideoDetail> fetchDetail(int vodId) async {
    final data = await _client.get('/v1/videos/$vodId');
    return VideoDetail.fromJson(asMap(data));
  }

  Future<ResolvedPlay> resolvePlayDetailed(
    String rawUrl, {
    String? customParseUrl,
    bool needsParse = false,
    String? from,
    String module = 'vod',
    int? mid,
  }) async {
    final url = rawUrl.trim().replaceAll(r'\/', '/');
    if (url.isEmpty) return const ResolvedPlay();
    if (_looksLikeMedia(url)) return ResolvedPlay(url: url);
    final uri = Uri.tryParse(url);
    final isHttp =
        uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
    if (!needsParse)
      return isHttp ? ResolvedPlay(url: url) : const ResolvedPlay();
    final query = <String, dynamic>{'url': url};
    if (from != null && from.trim().isNotEmpty) query['from'] = from.trim();
    final resolvedMid =
        mid ??
        (module == 'novel' || module == 'art'
            ? 2
            : module == 'comic' || module == 'manga'
            ? 12
            : module == 'drama'
            ? 13
            : 1);
    query['mid'] = resolvedMid;
    if (customParseUrl != null && customParseUrl.trim().isNotEmpty) {
      query['parse_api'] = customParseUrl.trim();
    }
    ResolvedPlay? parseOne(dynamic data) {
      if (data is String) {
        final v = data.trim();
        if (v.isEmpty) return null;
        if (v.startsWith('http://') || v.startsWith('https://'))
          return ResolvedPlay(url: v);
        return null;
      }
      final map = asMap(data);
      final dataMap = asMap(map['data']);
      final rawType =
          map['Type'] ?? map['type'] ?? dataMap['Type'] ?? dataMap['type'];
      final typeVal = asInt(rawType);
      final typeStr = asString(rawType).toLowerCase();
      String pick(Map m, List<String> keys) {
        for (final k in keys) {
          final v = asString(m[k]);
          if (v.isNotEmpty) return v;
        }
        return '';
      }

      final u = pick(map, ['url', 'play_url']).isNotEmpty
          ? pick(map, ['url', 'play_url'])
          : pick(dataMap, ['url', 'play_url']);
      final content = pick(map, ['content', 'text']).isNotEmpty
          ? pick(map, ['content', 'text'])
          : pick(dataMap, ['content', 'text']);
      final condSrc = map['Conditions'] is Map
          ? asMap(map['Conditions'])
          : asMap(dataMap['Conditions']);
      final conditions = <String, String>{};
      condSrc.forEach((k, v) {
        if (v != null) conditions[k.toString()] = v.toString();
      });
      final hdrSrc = map['header'] is Map
          ? asMap(map['header'])
          : asMap(dataMap['header']);
      final headers = <String, String>{};
      hdrSrc.forEach((k, v) {
        if (v != null) headers[k.toString()] = v.toString();
      });
      final exclude =
          pick(map, ['Exclude_content', 'exclude_content']).isNotEmpty
          ? pick(map, ['Exclude_content', 'exclude_content'])
          : pick(dataMap, ['Exclude_content', 'exclude_content']);
      final isSniff =
          typeVal == 1 || typeStr == 'sniff' || typeStr == 'webview';
      if (isSniff && u.isNotEmpty)
        return ResolvedPlay(
          url: u,
          sniff: true,
          sniffUrl: u,
          conditions: conditions,
          exclude: exclude,
          headers: headers,
          content: content,
        );
      if (content.isNotEmpty)
        return ResolvedPlay(url: u, headers: headers, content: content);
      if (u.isNotEmpty) return ResolvedPlay(url: u, headers: headers);
      // data 可能是字符串URL 或 图片URL数组（漫画解析）
      final dataVal = map['data'];
      if (dataVal is List) {
        final joined = dataVal
            .map((e) => asString(e).trim())
            .where((e) => e.isNotEmpty)
            .join('\n');
        if (joined.isNotEmpty) return ResolvedPlay(content: joined);
      }
      final dataStr = asString(map['data']);
      if (dataStr.startsWith('http://') || dataStr.startsWith('https://'))
        return ResolvedPlay(url: dataStr);
      if (dataStr.isNotEmpty && content.isEmpty && u.isEmpty) {
        return ResolvedPlay(content: dataStr);
      }
      return null;
    }

    try {
      final data = await _client.get('/v1/parse', query: query);
      final r = parseOne(data);
      if (r != null &&
          (r.url.isNotEmpty || r.sniffUrl.isNotEmpty || r.content.isNotEmpty))
        return r;
    } catch (_) {}
    return isHttp ? ResolvedPlay(url: url) : const ResolvedPlay();
  }

  /// 解析「需要 JSON 解析」的播放地址。
  ///
  /// 直链（.m3u8 / .mp4 等）由调用方直接播放；这里仅用于
  /// `play_list[].type == json` 或 `PLAYER-CODE-xxx` / `section:xxx`。
  Future<String?> resolvePlayUrl(
    String rawUrl, {
    String? customParseUrl,
    bool needsParse = false,
    String? from,
    String module = 'vod',
  }) async {
    final r = await resolvePlayDetailed(
      rawUrl,
      customParseUrl: customParseUrl,
      needsParse: needsParse,
      from: from,
      module: module,
    );
    if (r.url.isNotEmpty && !r.sniff) return r.url;
    // sniff模式但调用方不支持WebView嗅探时，不返回嗅探页URL
    return null;
  }

  bool _looksLikeMedia(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return false;
    }
    final path = uri.path.toLowerCase();
    const extensions = [
      '.m3u8',
      '.mp4',
      '.m4v',
      '.mov',
      '.mkv',
      '.webm',
      '.flv',
      '.f4v',
      '.ts',
      '.m2ts',
      '.mpd',
      '.avi',
      '.wmv',
      '.mpg',
      '.mpeg',
      '.3gp',
    ];
    return extensions.any(path.endsWith);
  }

  // ---------------------------------------------------------------- 评论

  Future<Paged<CommentItem>> fetchComments(
    int vodId, {
    int page = 1,
    int limit = 20,
    int mid = AppConfig.videoMid,
  }) async {
    final data = await _client.get(
      '/v1/comment/getComments',
      query: {'vod_id': vodId, 'mid': mid, 'page': page, 'limit': limit},
    );
    return Paged<CommentItem>.fromJson(data, CommentItem.fromJson);
  }

  Future<void> addComment(
    int vodId,
    String content, {
    int mid = AppConfig.videoMid,
    int pid = 0,
  }) async {
    await _client.post(
      '/v1/comment/addComment',
      data: {
        'vod_id': vodId,
        'mid': mid,
        'content': content,
        if (pid > 0) 'pid': pid,
      },
    );
  }

  Future<void> likeComment(int commentId) async {
    await _client.post(
      '/v1/comment/likeComment',
      data: {'comment_id': commentId},
    );
  }

  // ---------------------------------------------------------------- 用户

  void _syncUserAdState(Map<String, dynamic> map) {
    final v =
        map['user_noad_end_time'] ??
        map['noad_end_time'] ??
        map['userNoadEndTime'];
    final t = int.tryParse('${v ?? ''}') ?? 0;
    if (t > 0) AdsConfig.userNoadEndTime = t;
    if (t == 0 && map.containsKey('user_noad_end_time'))
      AdsConfig.userNoadEndTime = 0;

    final ve =
        map['user_end_time'] ?? map['vip_expire_time'] ?? map['end_time'];
    final vt = int.tryParse('${ve ?? ''}') ?? 0;
    if (map.containsKey('user_end_time') ||
        map.containsKey('vip_expire_time') ||
        map.containsKey('end_time')) {
      AdsConfig.userVipEndTime = vt;
    }
    final gid = map['group_id'] ?? map['groupId'];
    if (gid != null) {
      AdsConfig.userGroupId = int.tryParse('$gid') ?? AdsConfig.userGroupId;
    }
  }

  Future<LoginResult> login(String username, String password) async {
    final data = await _client.post(
      '/v1/user/login',
      data: {'username': username, 'password': password},
    );
    final map = asMap(data);
    final token = asString(map['token']);
    if (token.isEmpty) throw ApiException('登录失败：服务端未返回令牌');
    _syncUserAdState(map);
    final user = AppUser.fromJson({
      ...map,
      'user_name': map['user_name'] ?? map['username'],
    });
    return LoginResult(token: token, user: user);
  }

  // ---------------------------------------------------------------- 注册 / 重置

  /// 注册配置(是否开启、需要邮箱/手机、邀请码等)
  Future<Map<String, dynamic>> fetchRegisterConfig() async {
    final data = await _client.get('/v1/user/register_config');
    return {'invite_required': false, ...asMap(data)};
  }

  /// 发送验证码(邮箱/短信)。`ac` 场景:`register` / `reset`。
  Future<void> sendVerifyCode({required String ac, required String to}) async {
    await _client.post('/v1/user/send_code', data: {'ac': ac, 'to': to});
  }

  Future<void> register({
    required String username,
    required String password,
    String? nickname,
    String? email,
    String? phone,
    String? code,
    String? inviteCode,
  }) async {
    await _client.post(
      '/v1/user/register',
      data: {
        'username': username,
        'password': password,
        if (nickname != null && nickname.isNotEmpty) 'nickname': nickname,
        if (email != null && email.isNotEmpty) 'email': email,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
        if (code != null && code.isNotEmpty) 'code': code,
        if (inviteCode != null && inviteCode.isNotEmpty)
          'invite_code': inviteCode,
      },
    );
  }

  /// 重置密码:邮箱/手机 + 验证码 + 新密码。
  Future<void> resetPassword({
    required String to,
    required String code,
    required String newPassword,
  }) async {
    await _client.post(
      '/v1/user/reset_password',
      data: {'to': to, 'code': code, 'password': newPassword},
    );
  }

  // ---------------------------------------------------------------- 头像

  /// 上传头像,返回可访问的头像 URL。
  Future<String> uploadAvatar(List<int> bytes, String filename) async {
    final data = await _client.post(
      '/v1/user/avatar',
      data: FormData.fromMap({
        'avatar': MultipartFile.fromBytes(bytes, filename: filename),
      }),
    );
    final map = asMap(data);
    return asString(
      map['user_portrait'] ?? map['url'] ?? map['avatar'] ?? map['path'],
    );
  }

  /// 获取当前用户头像（后端头像接口）。
  Future<String> fetchAvatar() async {
    final data = await _client.get('/v1/user/avatar');
    final map = asMap(data);
    return asString(
      map['user_portrait'] ?? map['avatar'] ?? map['url'] ?? map['path'],
    );
  }

  /// 修改密码(已登录)
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await _client.post(
      '/v1/user/password',
      data: {'old_password': oldPassword, 'new_password': newPassword},
    );
  }

  Future<List<Map<String, dynamic>>> fetchLoginDevices() async {
    final data = await _client.get('/v1/user/devices');
    final map = asMap(data);
    final list = asList(map['list'] ?? data);
    return list.whereType<Map>().map((e) => asMap(e)).toList();
  }

  Future<void> deleteLoginDevice(int id) async {
    await _client.post('/v1/user/devices/$id', data: {'id': id});
  }

  Future<void> deleteOtherLoginDevices() async {
    await _client.post('/v1/user/devices', data: {'all_others': true});
  }

  Future<AppUser> fetchProfile() async {
    final data = await _client.get('/v1/user/info');
    return AppUser.fromJson(asMap(data));
  }

  Future<AppUser> updateProfile({
    String? nickname,
    String? qq,
    String? email,
    String? phone,
    String? gender,
    String? birthday,
  }) async {
    final data = await _client.post(
      '/v1/user/profile',
      data: {
        if (nickname != null) 'nickname': nickname.trim(),
        if (qq != null && qq.trim().isNotEmpty) 'qq': qq.trim(),
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (gender != null) 'gender': gender.trim(),
        if (birthday != null) 'birthday': birthday.trim(),
      },
    );
    final map = asMap(data);
    _syncUserAdState(map);
    return AppUser.fromJson(map);
  }

  Future<Map<String, dynamic>> fetchOAuthConfig() async {
    final data = await _client.get('/v1/user/oauth/config');
    return asMap(data);
  }

  Future<Map<String, dynamic>> fetchOAuthStart(String provider) async {
    final data = await _client.get('/v1/user/oauth/$provider');
    return asMap(data);
  }

  Future<Paged<FavoriteItem>> fetchFavorites({
    int page = 1,
    int limit = 20,
    int mid = AppConfig.videoMid,
  }) async {
    final data = await _client.get(
      '/v1/user/favorites',
      query: {'page': page, 'limit': limit, 'mid': mid},
    );
    return Paged<FavoriteItem>.fromJson(data, FavoriteItem.fromJson);
  }

  Future<Paged<FavoriteItem>> fetchLikes({
    int page = 1,
    int limit = 20,
    int mid = AppConfig.videoMid,
  }) async {
    final data = await _client.get(
      '/v1/user/likes',
      query: {'page': page, 'limit': limit, 'mid': mid},
    );
    return Paged<FavoriteItem>.fromJson(data, FavoriteItem.fromJson);
  }

  Future<bool> isFavorite(int vodId, {int mid = AppConfig.videoMid}) async {
    final data = await _client.get(
      '/v1/user/isfavorite',
      query: {'vod_id': vodId, 'mid': mid},
    );
    return asBool(asMap(data)['favorites']);
  }

  /// 收藏或取消收藏。取消收藏需要 favorite_id，返回 null 表示未知。
  Future<int?> toggleFavorite({
    required int vodId,
    required bool favorite,
    int mid = AppConfig.videoMid,
    int? favoriteId,
  }) async {
    if (!favorite) {
      if (favoriteId == null || favoriteId <= 0) {
        final list = await fetchFavorites(page: 1, limit: 100, mid: mid);
        final match = list.items
            .where((item) => item.vodId == vodId && item.mid == mid)
            .toList(growable: false);
        favoriteId = match.isEmpty ? null : match.first.favoriteId;
      }
      if (favoriteId != null && favoriteId > 0) {
        await _client.delete('/v1/user/favorites/$favoriteId');
      }
      return null;
    }

    final data = await _client.post(
      '/v1/user/favorites',
      data: {'vod_id': vodId, 'mid': mid},
    );
    return asInt(asMap(data)['favorite_id']);
  }

  Future<HistoryItem?> fetchHistoryItem({
    required int vodId,
    int? mid,
    int? episodeIndex,
  }) async {
    final data = await fetchHistory(
      mid: mid ?? AppConfig.videoMid,
      page: 1,
      limit: 50,
    );
    for (final item in data.items) {
      if (item.vodId != vodId) continue;
      // episodeIndex 为 null 时返回该作品的第一条记录；
      // 指定章节时才返回匹配的章节记录，否则返回 null（避免误用其他章节的进度）。
      if (episodeIndex == null || item.episodeIndex == episodeIndex)
        return item;
    }
    return null;
  }

  Future<Paged<HistoryItem>> fetchHistory({
    int page = 1,
    int limit = 20,
    int mid = AppConfig.videoMid,
  }) async {
    final data = await _client.get(
      '/v1/user/history',
      query: {'page': page, 'limit': limit, 'mid': mid},
    );
    return Paged<HistoryItem>.fromJson(data, HistoryItem.fromJson);
  }

  Future<Paged<HistoryItem>> fetchHistoryForModule({
    required int mid,
    int page = 1,
    int limit = 100,
  }) async {
    final data = await _client.get(
      '/v1/user/history',
      query: {'page': page, 'limit': limit, 'mid': mid},
    );
    return Paged<HistoryItem>.fromJson(data, HistoryItem.fromJson);
  }

  Future<void> addHistory({
    required int vodId,
    int mid = AppConfig.videoMid,
    int episodeIndex = 0,
    int progress = 0,
    int duration = 0,
    String playSource = '',
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final reqId =
        '${vodId}_${mid}_${episodeIndex}_${progress}_${duration}_$now';
    await _client.post(
      '/v1/user/history',
      data: {
        'vod_id': vodId,
        'mid': mid,
        'episode_index': episodeIndex,
        'play_progress': progress,
        'play_duration': duration,
        'play_source': playSource,
        'client_ts': now,
        'req_id': reqId,
      },
    );
  }

  Future<void> deleteHistory(int historyId) async {
    await _client.delete('/v1/user/history/$historyId');
  }

  Future<void> clearHistory({int mid = 0}) async {
    final query = <String, dynamic>{};
    if (mid > 0) query['mid'] = mid;
    await _client.delete(
      '/v1/user/history/all',
      query: query.isEmpty ? null : query,
    );
  }

  Future<void> reportPlayFail({
    required int vodId,
    String vodName = '',
    int vodSid = 0,
    int vodNid = 0,
    String playFrom = '',
    int mid = 1,
  }) async {
    try {
      await _client.post(
        '/v1/play/report_fail',
        data: {
          'vod_id': vodId,
          'vod_name': vodName,
          'vod_sid': vodSid,
          'vod_nid': vodNid,
          'play_from': playFrom,
          'mid': mid,
        },
      );
    } catch (_) {}
  }

  Future<bool> isLiked(int vodId, {int mid = AppConfig.videoMid}) async {
    final data = await _client.get(
      '/v1/user/isliked',
      query: {'vod_id': vodId, 'mid': mid},
    );
    return asBool(asMap(data)['liked']);
  }

  Future<bool> toggleLike({
    required int vodId,
    required bool like,
    int mid = AppConfig.videoMid,
  }) async {
    final data = await _client.post(
      '/v1/user/like',
      data: {'vod_id': vodId, 'mid': mid, 'dianzan': like},
    );
    return asBool(asMap(data)['zan'], like);
  }

  // ---------------------------------------------------------------- 其他

  Future<List<Map<String, String>>> fetchCustomMenus() async {
    try {
      final data = await _client.get('/v1/custom_menus');
      final list = asList(data);
      return list
          .map((e) {
            final m = asMap(e);
            return {
              'name': asString(m['name']),
              'icon': asString(m['icon']),
              'url': asString(m['url']),
            };
          })
          .where((m) => (m['name'] ?? '').isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Map<String, bool>? cachedModuleConfig;

  Future<Map<String, bool>> fetchModuleConfig() async {
    final data = await _client.get('/v1/module_config');
    final map = asMap(data);
    final nested = asMap(map['data']);
    final modules = asMap(map['modules']);
    final source = modules.isNotEmpty
        ? modules
        : nested.isNotEmpty
        ? nested
        : map;
    final result = source.map((key, value) => MapEntry(key, asBool(value)));
    cachedModuleConfig = result;
    return result;
  }

  Future<Paged<NoticeItem>> fetchNotices({int page = 1, int limit = 20}) async {
    final data = await _client.get(
      '/v1/notice/list',
      query: {'page': page, 'limit': limit},
    );
    return Paged<NoticeItem>.fromJson(data, NoticeItem.fromJson);
  }

  Future<Map<String, dynamic>> fetchNoticeDetail(int id) async {
    final data = await _client.get('/v1/notice/detail', query: {'id': id});
    return asMap(data);
  }

  /// 消息中心：`type` 为 reply / like / system。
  Future<Paged<Map<String, dynamic>>> fetchMessages({
    required String type,
    int page = 1,
    int limit = 20,
  }) async {
    final data = await _client.get(
      '/v1/user/messages',
      query: {'type': type, 'page': page, 'limit': limit},
    );
    return Paged<Map<String, dynamic>>.fromJson(data, (j) => j);
  }

  Future<Map<String, int>> fetchUnreadMessageCounts() async {
    final data = await _client.get('/v1/user/messages/unread-count');
    final map = asMap(data);
    int pick(String k) => asInt(map[k]);
    return {
      'total': pick('total') > 0 ? pick('total') : pick('count'),
      'reply': pick('reply'),
      'like': pick('like'),
      'system': pick('system'),
    };
  }

  Future<void> markAllMessagesRead() async {
    await _client.post('/v1/user/messages/read-all', data: const {});
  }

  Future<Paged<Map<String, dynamic>>> fetchUserFeedback({
    int page = 1,
    int limit = 20,
  }) async {
    final data = await _client.get(
      '/v1/user/feedback',
      query: {'page': page, 'limit': limit},
    );
    return Paged<Map<String, dynamic>>.fromJson(data, (j) => j);
  }

  /// 删除自己的评论。
  Future<void> deleteComment(int commentId) async {
    await _client.post(
      '/v1/comment/deleteComment',
      data: {'comment_id': commentId},
    );
  }

  /// 给影评 / 评分点赞。
  Future<bool> likeReview({required int reviewId, required bool like}) async {
    final data = await _client.post(
      '/v1/score/like',
      data: {'comment_id': reviewId, 'dianzan': like},
    );
    return asBool(asMap(data)['zan'], like);
  }

  /// 举报影评 / 评分。
  Future<void> reportReview(int reviewId) async {
    await _client.post('/v1/score/report', data: {'review_id': reviewId});
  }

  /// 分类扩展筛选条（年份 / 地区 / 类型等）。
  Future<Map<String, dynamic>> fetchVodExtends({
    int typeId = 0,
    int mid = 1,
  }) async {
    final data = await _client.get(
      '/v1/vod_extends',
      query: {if (typeId > 0) 'type_id': typeId, if (mid > 0) 'mid': mid},
    );
    final map = asMap(data);
    final nested = asMap(map['data']);
    return nested.isNotEmpty ? nested : map;
  }

  /// 通用扩展筛选列表（支持 vod/小说/漫画/短剧）。
  Future<Paged<Map<String, dynamic>>> fetchVodExtendList({
    required int typeId,
    int mid = 1,
    int page = 1,
    int limit = AppConfig.pageSize,
    String area = '',
    String year = '',
    String lang = '',
    String className = '',
    String sort = '',
  }) async {
    final data = await _client.get(
      '/v1/vod_extend_list',
      query: {
        'type_id': typeId,
        if (mid > 0) 'mid': mid,
        'page': page,
        'limit': limit,
        if (area.isNotEmpty) 'area': area,
        if (year.isNotEmpty) 'year': year,
        if (lang.isNotEmpty) 'lang': lang,
        if (className.isNotEmpty) 'class': className,
        if (sort.isNotEmpty) 'sort': sort,
      },
    );
    return Paged<Map<String, dynamic>>.fromJson(data, (j) => j);
  }

  /// 把接口返回的相对地址补成绝对 URL。
  String resolveUrl(String? raw) => _client.resolveUrl(raw);

  /// 拉取小说正文等纯文本 / HTML。
  Future<String> fetchText(String url) => _client.fetchText(url);

  Future<dynamic> getLegacy(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) => _client.get(path, query: queryParameters);

  Future<dynamic> postLegacy(String path, {dynamic data}) =>
      _client.post(path, data: data);

  // ---------------------------------------------------------------- 弹幕

  /// 拉取指定视频+剧集的弹幕。返回 `{time:sec, text:string, color:string?, mode:int?}` 列表。
  Future<List<Map<String, dynamic>>> fetchDanmaku(
    int vodId, {
    int episodeIndex = 0,
    int? mid,
  }) async {
    final data = await _client.get(
      '/v1/user/danmaku',
      query: {
        'vod_id': vodId,
        'mid': mid ?? AppConfig.videoMid,
        'episode_index': episodeIndex,
      },
    );
    final list = data is List ? data : asMap(data)['list'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
        .toList(growable: false);
  }

  /// 发送弹幕。`time` 视频播放位置(秒),`mode` 0滚动 1顶部 2底部。
  Future<void> sendDanmaku({
    required int vodId,
    required int episodeIndex,
    required int time,
    required String text,
    String? color,
    int mode = 0,
    int? mid,
  }) async {
    await _client.post(
      '/v1/user/danmaku',
      data: {
        'vod_id': vodId,
        'mid': mid ?? AppConfig.videoMid,
        'episode_index': episodeIndex,
        'time': time,
        'text': text,
        if (color != null && color.isNotEmpty) 'color': color,
        'mode': mode,
      },
    );
  }

  // ---------------------------------------------------------------- 评分 / 影评

  Future<Map<String, dynamic>> fetchScoreAverage(int vodId, {int? mid}) async {
    final data = await _client.get(
      '/v1/score/average',
      query: {'vod_id': vodId, 'mid': mid ?? AppConfig.videoMid},
    );
    return asMap(data);
  }

  Future<Map<String, dynamic>> fetchScoreDetails(int vodId, {int? mid}) async {
    final data = await _client.get(
      '/v1/score/details',
      query: {'vod_id': vodId, 'mid': mid ?? AppConfig.videoMid},
    );
    return asMap(data);
  }

  Future<void> submitScore({
    required int vodId,
    required double score,
    String? content,
    int? mid,
  }) async {
    await _client.post(
      '/v1/score/add',
      data: {
        'vod_id': vodId,
        'mid': mid ?? AppConfig.videoMid,
        'score': score,
        if (content != null && content.isNotEmpty) 'content': content,
      },
    );
  }

  Future<Map<String, dynamic>> submitScoreResult({
    required int vodId,
    required double score,
    String? content,
    int? mid,
  }) async {
    final data = await _client.post(
      '/v1/score/add',
      data: {
        'vod_id': vodId,
        'mid': mid ?? AppConfig.videoMid,
        'score': score,
        if (content != null && content.isNotEmpty) 'content': content,
      },
    );
    final map = asMap(data);
    final nested = asMap(map['data']);
    return nested.isNotEmpty ? nested : map;
  }

  Future<Paged<Map<String, dynamic>>> fetchReviews(
    int vodId, {
    int page = 1,
    int limit = 20,
    int? mid,
  }) async {
    final data = await _client.get(
      '/v1/score/list',
      query: {
        'vod_id': vodId,
        'mid': mid ?? AppConfig.videoMid,
        'page': page,
        'limit': limit,
      },
    );
    return Paged<Map<String, dynamic>>.fromJson(data, (j) => j);
  }

  // ---------------------------------------------------------------- 排行榜 / 排期

  /// 今日排行榜。
  Future<List<VideoItem>> fetchTopDay({int limit = 50}) async {
    final data = await _client.get('/v1/top_day', query: {'limit': limit});
    return VideoItem.listFrom(data);
  }

  /// 通用排行(可按类型)。
  Future<Paged<VideoItem>> fetchTop({
    int typeId = 0,
    int page = 1,
    int limit = 30,
  }) async {
    final data = await _client.get(
      '/v1/top',
      query: {'type_id': typeId, 'page': page, 'limit': limit},
    );
    return Paged<VideoItem>.fromJson(data, VideoItem.fromJson);
  }

  /// 更新排期(按周一~周日分组)。
  Future<Map<String, List<VideoItem>>> fetchSchedule({
    int weekOffset = 0,
  }) async {
    final data = await _client.get(
      '/v1/schedule',
      query: {'week_offset': weekOffset},
    );
    final map = asMap(data);
    final schedule = map['schedule'] is Map ? asMap(map['schedule']) : map;
    final groups = schedule.map<String, List<VideoItem>>(
      (key, value) => MapEntry(key, VideoItem.listFrom(value)),
    );
    if (map['banner'] is List) {
      groups['banner'] = VideoItem.listFrom(map['banner']);
    }
    return groups;
  }

  Future<Map<String, dynamic>> checkUpdate({
    required String platform,
    required String version,
  }) async {
    final data = await _client.get(
      '/v1/check_update',
      query: {'platform': platform, 'version': version},
    );
    return asMap(data);
  }

  // ---------------------------------------------------------------- 直播

  Future<List<Map<String, dynamic>>> fetchLiveCategories() async {
    final data = await _client.get('/v1/live/category');
    final list = data is List ? data : asMap(data)['list'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
        .toList(growable: false);
  }

  Future<Paged<Map<String, dynamic>>> fetchLiveList({
    int categoryId = 0,
    String keyword = '',
    int page = 1,
    int limit = 30,
  }) async {
    final data = await _client.get(
      '/v1/live/list',
      query: {
        'cate_id': categoryId,
        if (keyword.trim().isNotEmpty) 'name': keyword.trim(),
        'page': page,
        'limit': limit,
      },
    );
    return Paged<Map<String, dynamic>>.fromJson(data, (j) => j);
  }

  /// 直播详情，`info.live_url_list` 为多线路 `{name, url}` 列表。
  Future<Map<String, dynamic>> fetchLiveDetail(int liveId) async {
    final data = await _client.get(
      '/v1/live/detail',
      query: {'live_id': liveId},
    );
    final map = asMap(data);
    final info = asMap(map['info']);
    return info.isEmpty ? map : info;
  }

  // ---------------------------------------------------------------- 小说 / 漫画 / 短剧

  static Paged<Map<String, dynamic>>? _novelListCache;

  Future<Paged<Map<String, dynamic>>> fetchNovelList({
    int typeId = 0,
    String keyword = '',
    String level = '',
    String order = '',
    int page = 1,
    int limit = 30,
    bool forceRefresh = false,
  }) async {
    final cacheable =
        !forceRefresh &&
        typeId == 0 &&
        keyword.trim().isEmpty &&
        level.trim().isEmpty &&
        order.trim().isEmpty &&
        page == 1;
    if (cacheable && _novelListCache != null) return _novelListCache!;
    final data = await _client.get(
      '/v1/novel/list',
      query: {
        'type_id': typeId,
        if (keyword.trim().isNotEmpty) 'keyword': keyword.trim(),
        if (level.trim().isNotEmpty) 'level': level.trim(),
        if (order.trim().isNotEmpty) 'order': order.trim(),
        'page': page,
        'limit': limit,
      },
    );
    final res = Paged<Map<String, dynamic>>.fromJson(data, (j) => j);
    if (cacheable) _novelListCache = res;
    return res;
  }

  Future<Map<String, dynamic>> fetchNovelDetail(int artId) async {
    final data = await _client.get(
      '/v1/novel/detail',
      query: {'art_id': artId},
    );
    return asMap(data);
  }

  Future<List<Map<String, dynamic>>> fetchNovelChapters(int artId) async {
    final data = await _client.get(
      '/v1/novel/chapters',
      query: {'art_id': artId},
    );
    final list = data is List ? data : asMap(data)['list'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
        .toList(growable: false);
  }

  static Paged<Map<String, dynamic>>? _comicListCache;

  Future<Paged<Map<String, dynamic>>> fetchComicList({
    int typeId = 0,
    String keyword = '',
    String level = '',
    String order = '',
    int page = 1,
    int limit = 30,
    bool forceRefresh = false,
  }) async {
    final cacheable =
        !forceRefresh &&
        typeId == 0 &&
        keyword.trim().isEmpty &&
        level.trim().isEmpty &&
        order.trim().isEmpty &&
        page == 1;
    if (cacheable && _comicListCache != null) return _comicListCache!;
    final data = await _client.get(
      '/v1/comic/list',
      query: {
        'type_id': typeId,
        if (keyword.trim().isNotEmpty) 'keyword': keyword.trim(),
        if (level.trim().isNotEmpty) 'level': level.trim(),
        if (order.trim().isNotEmpty) 'order': order.trim(),
        'page': page,
        'limit': limit,
      },
    );
    final res = Paged<Map<String, dynamic>>.fromJson(data, (j) => j);
    if (cacheable) _comicListCache = res;
    return res;
  }

  Future<Map<String, dynamic>> fetchComicDetail(int mangaId) async {
    final data = await _client.get(
      '/v1/comic/detail',
      query: {'manga_id': mangaId},
    );
    return asMap(data);
  }

  Future<List<Map<String, dynamic>>> fetchComicChapters(int mangaId) async {
    final data = await _client.get(
      '/v1/comic/chapters',
      query: {'manga_id': mangaId},
    );
    final list = data is List ? data : asMap(data)['list'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
        .toList(growable: false);
  }

  static Paged<Map<String, dynamic>>? _dramaListCache;

  Future<Paged<Map<String, dynamic>>> fetchDramaList({
    int typeId = 0,
    String keyword = '',
    int page = 1,
    int limit = 30,
    bool forceRefresh = false,
  }) async {
    final cacheable =
        !forceRefresh && typeId == 0 && keyword.trim().isEmpty && page == 1;
    if (cacheable && _dramaListCache != null) return _dramaListCache!;
    final data = await _client.get(
      '/v1/drama/list',
      query: {
        'type_id': typeId,
        if (keyword.trim().isNotEmpty) 'keyword': keyword.trim(),
        'page': page,
        'limit': limit,
      },
    );
    final res = Paged<Map<String, dynamic>>.fromJson(data, (j) => j);
    if (cacheable) _dramaListCache = res;
    return res;
  }

  Future<Map<String, dynamic>> fetchDramaDetail(int vodId) async {
    final data = await _client.get(
      '/v1/drama/detail',
      query: {'vod_id': vodId},
    );
    return asMap(data);
  }

  /// 短剧详情（结构与视频详情一致，可直接交给播放器）。
  Future<VideoDetail> fetchDramaVideoDetail(int vodId) async {
    final data = await fetchDramaDetail(vodId);
    return VideoDetail.fromJson(data);
  }

  // ---------------------------------------------------------------- 会员 / 支付

  Future<Map<String, dynamic>> fetchMemberInfo() async {
    final data = await _client.get('/v1/user/member');
    return asMap(data);
  }

  Future<Map<String, dynamic>> redeemCard(String code) async {
    final data = await _client.post(
      '/v1/user/card_redeem',
      data: {'code': code},
    );
    return asMap(data);
  }

  Future<Map<String, dynamic>> buyMallGoods({
    required int goodsId,
    String payType = 'points',
  }) async {
    final data = await _client.post(
      '/v1/mall/buy',
      data: {'goods_id': goodsId, 'pay_type': payType},
    );
    return asMap(data);
  }

  Future<Map<String, dynamic>> reportAdWatchReward({
    required String transId,
  }) async {
    final data = await _client.post(
      '/v1/advert/reward_callback',
      data: {'trans_id': transId, 'user_id': Session.instance.user?.id ?? 0},
    );
    return asMap(data);
  }

  Future<void> reportAdEvent({
    required String event,
    String adType = '',
    String sdk = '',
    String slot = '',
    String scene = '',
    String transId = '',
    String error = '',
  }) async {
    try {
      await _client.post(
        '/v1/advert/event',
        data: {
          'event': event,
          'ad_type': adType,
          'sdk': sdk,
          'slot': slot,
          'scene': scene,
          'trans_id': transId,
          'error': error,
          'user_id': Session.instance.user?.id ?? 0,
        },
      );
    } catch (_) {
      // 统计上报失败不影响广告流程
    }
  }

  Future<Map<String, dynamic>> fetchPaymentConfig() async {
    final data = await _client.get('/v1/payment/config');
    return asMap(data);
  }

  Future<Map<String, dynamic>> createPaymentOrder({
    required num price,
    String payType = '',
  }) async {
    final data = await _client.post(
      '/v1/payment/create',
      data: {'price': price, if (payType.isNotEmpty) 'pay_type': payType},
    );
    return asMap(data);
  }

  Future<Map<String, dynamic>> goPay({
    required String orderCode,
    String payType = '',
    String? payment,
  }) async {
    final data = await _client.post(
      '/v1/payment/gopay',
      data: {
        'order_code': orderCode,
        if (payType.isNotEmpty) 'pay_type': payType,
        if (payment != null && payment.isNotEmpty) 'payment': payment,
      },
    );
    return asMap(data);
  }

  Future<List<Map<String, dynamic>>> fetchPaymentOrders() async {
    final data = await _client.get('/v1/payment/orders');
    return asList(asMap(data)['list'])
        .map(asMap)
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> queryPaymentOrder(String orderId) async {
    final data = await _client.get(
      '/v1/payment/order_status',
      query: {'order_code': orderId},
    );
    return asMap(data);
  }

  // ---------------------------------------------------------------- 任务

  Future<Map<String, dynamic>> fetchTaskList() async {
    final data = await _client.get('/v1/task/list');
    return asMap(data);
  }

  Future<Map<String, dynamic>> signIn() async {
    final data = await _client.post('/v1/task/sign', data: const {});
    return asMap(data);
  }

  Future<Map<String, dynamic>> claimTask(int taskId) async {
    final data = await _client.post(
      '/v1/task/claim',
      data: {'task_id': taskId},
    );
    return asMap(data);
  }

  Future<Map<String, dynamic>> claimMilestone(int milestoneId) async {
    final data = await _client.post(
      '/v1/task/claim_milestone',
      data: {'milestone_id': milestoneId},
    );
    return asMap(data);
  }

  // ---------------------------------------------------------------- 一起看

  Future<Map<String, dynamic>> createWatchRoom({
    required String roomName,
    required int vodId,
    required String vodName,
    required String userName,
    int maxUsers = 10,
    String? password,
    String? playUrl,
    Map<String, String>? playHeaders,
    int? episodeIndex,
    int? sourceIndex,
  }) async {
    final data = await _client.post(
      '/v1/watch/create',
      data: {
        'room_name': roomName,
        'vod_id': vodId,
        'vod_name': vodName,
        'user_name': userName,
        'max_users': maxUsers,
        if (password != null && password.isNotEmpty) 'password': password,
        if (playUrl != null && playUrl.isNotEmpty) 'play_url': playUrl,
        if (playHeaders != null && playHeaders.isNotEmpty)
          'play_headers': jsonEncode(playHeaders),
        if (episodeIndex != null) 'episode_index': episodeIndex,
        if (episodeIndex != null) 'episode': episodeIndex.toString(),
        if (sourceIndex != null) 'source_index': sourceIndex,
      },
    );
    final map = asMap(data);
    final nested = asMap(map['data']);
    return nested.isNotEmpty ? nested : map;
  }

  Future<List<Map<String, dynamic>>> fetchWatchRooms({
    int? vodId,
    String? keyword,
  }) async {
    final data = await _client.get(
      '/v1/watch/list',
      query: {
        'page': 1,
        'limit': 50,
        if (vodId != null && vodId > 0) 'vod_id': vodId,
        if (keyword != null && keyword.isNotEmpty) 'keyword': keyword,
      },
    );
    final raw = data is List
        ? data
        : asMap(data)['list'] ?? asMap(data)['data'];
    return asList(raw)
        .map(asMap)
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> joinWatchRoom({
    required int roomId,
    String? password,
  }) async {
    final data = await _client.post(
      '/v1/watch/join',
      data: {
        'room_id': roomId,
        if (password != null && password.isNotEmpty) 'password': password,
      },
    );
    final map = asMap(data);
    final nested = asMap(map['data']);
    return nested.isNotEmpty ? nested : map;
  }

  Future<void> closeWatchRoom(int roomId) async {
    await _client.post('/v1/watch/close', data: {'room_id': roomId});
  }

  /// ApiClient 已经拆过一次 data 信封，这里再兼容一次后端直接返回 data 的情况。
  Future<WatchResolvedPlayCache> getWatchResolvedPlayCache({
    required int vodId,
    required int sourceIndex,
    required int episodeIndex,
    required String rawUrl,
  }) async {
    final data = await _client.get(
      '/v1/watch/resolve_cache',
      query: {
        'vod_id': vodId,
        'source_index': sourceIndex,
        'episode_index': episodeIndex,
        'raw_url': rawUrl,
      },
    );
    final outer = asMap(data);
    final map = outer.containsKey('url') ? outer : asMap(outer['data']);
    final url = asString(map['url']).trim();
    final rawHeaders = map['headers'];
    final headers = <String, String>{};
    if (rawHeaders is Map) {
      rawHeaders.forEach((key, value) {
        final k = asString(key).trim();
        if (k.isNotEmpty) headers[k] = asString(value).trim();
      });
    }
    return WatchResolvedPlayCache(url: url, headers: headers);
  }

  Future<void> setWatchResolvedPlayCache({
    required int vodId,
    required int sourceIndex,
    required int episodeIndex,
    required String rawUrl,
    required String url,
    Map<String, String>? headers,
  }) async {
    await _client.post(
      '/v1/watch/resolve_cache',
      data: {
        'vod_id': vodId,
        'source_index': sourceIndex,
        'episode_index': episodeIndex,
        'raw_url': rawUrl,
        'url': url,
        // 请求头决定源站是否放行，必须与 URL 一起缓存。
        'headers': jsonEncode(headers ?? const <String, String>{}),
      },
    );
  }

  // ---------------------------------------------------------------- TV 扫码登录

  Future<Map<String, dynamic>> queryTvTicket(String ticket) async {
    final data = await _client.get(
      '/v1/tv/ticket/detail',
      query: {'ticket': ticket},
    );
    return asMap(data);
  }

  Future<void> confirmTvTicket(String ticket) async {
    await _client.post('/v1/tv/ticket/confirm', data: {'ticket': ticket});
  }

  // ---------------------------------------------------------------- 反馈 / 广告

  Future<void> submitFeedback({
    required String content,
    String? contact,
  }) async {
    await _client.post(
      '/v1/feedback',
      data: {
        'content': content,
        if (contact != null && contact.isNotEmpty) 'contact': contact,
      },
    );
  }

  Future<Map<String, dynamic>> fetchAdvertConfig({String? platform}) async {
    final data = await _client.get(
      '/v1/advert/config',
      query: {
        if (platform != null && platform.isNotEmpty) 'platform': platform,
      },
    );
    return asMap(data);
  }
}

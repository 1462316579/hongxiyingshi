import 'package:idsfun/mobile/core/app_log.dart';

import 'dart:convert';
import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as encrypt;

import 'package:dio/dio.dart';
import 'package:idsfun/mobile/core/api/api_client.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:idsfun/mobile/reference/models/content_chapter.dart';
import 'package:idsfun/mobile/core/api/mobile_api.dart';
import 'package:idsfun/mobile/core/session.dart';
import 'package:idsfun/mobile/reference/models/user_model.dart';

/// OVO API管理器
///
/// 用于处理与OVO API的所有交互，包括请求、响应解密等
class OvoApiManager {
  static final OvoApiManager _instance = OvoApiManager._internal();

  /// 基础URL
  ///
  /// Go 后端把 APP 接口挂在 `/api` 下，路径再拼 `/v1/...`。
  /// 可用 `--dart-define=API_BASE_URL=https://your-host/api` 覆盖。
  String get _baseUrl => ApiClient.instance.baseUrl;

  String get baseUrl => _baseUrl.replaceAll(RegExp(r'/+$'), '');

  /// Dio实例
  late Dio _dio;

  /// 加密密钥
  String? _encryptKey = '8f7c6447db47a8790492cfaa7fa80827';
  String? _token;

  /// 工厂构造函数
  factory OvoApiManager() {
    return _instance;
  }

  /// 私有构造函数
  OvoApiManager._internal() {
    _initDio();
  }

  /// 初始化Dio
  void _initDio() {
    _dio = Dio();
    _dio.options.baseUrl = baseUrl;
    _dio.options.connectTimeout = const Duration(seconds: 30);
    _dio.options.receiveTimeout = const Duration(seconds: 30);
    _dio.options.headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
  }

  /// 设置加密密钥
  void setEncryptKey(String key) {
    _encryptKey = key;
  }

  /// 获取加密密钥
  String? getEncryptKey() {
    return _encryptKey;
  }

  void _syncApiClient() {
    final client = ApiClient.instance;
    _dio.options.baseUrl = client.baseUrl;
    final token = client.token;
    if (token == null || token.isEmpty) {
      _dio.options.headers.remove("Authorization");
    } else {
      _dio.options.headers["Authorization"] = "Bearer $token";
    }
  }

  void setToken(String token) {
    _token = token;
    ApiClient.instance.setToken(token);
    unawaited(Session.instance.setLegacyToken(token));
  }

  String? getToken() => _token ?? ApiClient.instance.token;

  void clearToken() {
    _token = null;
    ApiClient.instance.clearToken();
  }

  String resolveServerUrl(String? url) {
    return MobileApi.instance.resolveUrl(url);
  }

  Future<List<dynamic>> getBanners() => MobileApi.instance.fetchBanners().then(
    (items) => items
        .map(
          (item) => <String, dynamic>{
            'vod_id': item.vodId,
            'vod_name': item.name,
            'image_url': MobileApi.instance.imageUrl(item.imageUrl),
          },
        )
        .toList(),
  );

  Future<List<dynamic>> getHotVedios() => MobileApi.instance.fetchHot().then(
    (items) => items
        .map(
          (item) => <String, dynamic>{
            'vod_id': item.id,
            'vod_name': item.name,
            'vod_pic': MobileApi.instance.imageUrl(item.pic),
            'vod_remarks': item.remarks,
            'vod_level': item.level,
          },
        )
        .toList(),
  );

  Future<List<dynamic>> getAllTypes({int typeMid = 1}) => MobileApi.instance
      .fetchTypes(mid: typeMid)
      .then(
        (items) => items
            .map(
              (item) => <String, dynamic>{
                'type_id': item.id,
                'type_name': item.name,
                'type_en': item.en,
                'type_pid': item.parentId,
              },
            )
            .toList(),
      );

  /// Builds the "一起看" WebSocket URL for a room.
  ///
  /// Go 端 websocket 握手是 `/api/v1/watch/ws?room_id=...&token=...`，
  /// token 必须放在 query（浏览器/客户端无法给 WS upgrade 设置自定义头）。
  String watchRoomWsUrl(
    int roomId,
    String token, {
    String userName = '',
    String password = '',
  }) {
    final uri = Uri.parse(baseUrl);
    final wsScheme = uri.scheme == 'https' ? 'wss' : 'ws';
    var basePath = uri.path.replaceFirst(RegExp(r'/api\.php/?$'), '');
    basePath = basePath.replaceAll(RegExp(r'/+$'), '');
    final params = <String, String>{
      'room_id': roomId.toString(),
      'token': token,
      if (userName.isNotEmpty) 'user_name': userName,
      if (password.isNotEmpty) 'password': password,
    };
    return Uri(
      scheme: wsScheme,
      host: uri.host,
      port: uri.port,
      path: '$basePath/v1/watch/ws',
      queryParameters: params,
    ).toString();
  }

  /// 给后端返回的 `ws_url` 补齐鉴权 query。
  String completeWatchRoomWsUrl(
    String wsUrl,
    int roomId,
    String token, {
    String userName = '',
    String password = '',
  }) {
    final uri = Uri.parse(wsUrl);
    final params = <String, String>{...uri.queryParameters};
    params
      ..['room_id'] = roomId.toString()
      ..['token'] = token;
    if (userName.isNotEmpty) params['user_name'] = userName;
    if (password.isNotEmpty) params['password'] = password;
    return uri.replace(queryParameters: params).toString();
  }

  /// 创建房间并立即加入。
  ///
  /// Go 的 CreateRoom 不会给创建者授 WS 权限，私密房必须再 JoinRoom 一次，
  /// 否则 /v1/watch/ws 握手会被拒绝。这里把两步合并，返回合并后的房间信息
  /// （包含 room_id / ws_url / vod_id / vod_name）。
  Future<Map<String, dynamic>> createAndJoinWatchRoom({
    required String roomName,
    required int vodId,
    required String vodName,
    required String userName,
    String password = '',
    int userId = 0,
    String? playUrl,
    Map<String, String>? headers,
    int? episodeIndex,
    int? sourceIndex,
    String? rawUrl,
  }) async {
    final created = await post(
      '/v1/watch/create',
      data: {
        'room_name': roomName,
        'vod_id': vodId,
        'vod_name': vodName,
        'user_name': userName,
        'password': password,
        if (userId > 0) 'user_id': userId,
        // 房主解析一次后缓存直链，其他人进房直接复用，不再二次解析
        if (playUrl != null && playUrl.isNotEmpty) 'play_url': playUrl,
        // 没有请求头的直链在别人手机上大概率放不出来。
        if (headers != null && headers.isNotEmpty)
          'play_headers': jsonEncode(headers),
        if (episodeIndex != null) 'episode_index': episodeIndex,
        if (sourceIndex != null) 'source_index': sourceIndex,
        if (rawUrl != null && rawUrl.isNotEmpty) 'raw_url': rawUrl,
      },
    );
    final info = created is Map
        ? Map<String, dynamic>.from(
            created['data'] is Map ? created['data'] as Map : created,
          )
        : <String, dynamic>{};
    final roomId = int.tryParse(info['room_id']?.toString() ?? '') ?? 0;
    if (roomId <= 0) {
      throw Exception(info['msg']?.toString() ?? '创建房间失败');
    }

    final joined = await post(
      '/v1/watch/join',
      data: {
        'room_id': roomId,
        'password': password,
        if (userId > 0) 'user_id': userId,
      },
    );
    final joinInfo = joined is Map
        ? Map<String, dynamic>.from(
            joined['data'] is Map ? joined['data'] as Map : joined,
          )
        : <String, dynamic>{};
    return <String, dynamic>{
      ...info,
      ...joinInfo,
      'room_id': roomId,
      'vod_id': vodId,
      'vod_name': vodName,
    };
  }

  /// ---------- 会员 / 充值 / 支付 ----------

  /// 会员页数据：套餐来自后台会员商品配置，没有配置时返回空列表。
  Future<Map<String, dynamic>> getMemberInfo() async {
    final res = await get('/v1/user/member');
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getPaymentConfig() async {
    final res = await get('/v1/payment/config');
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getOAuthProviders() async {
    final res = await get('/v1/user/oauth/config');
    final data = res is Map ? res['data'] as Map? ?? res : null;
    final providers = data?['providers'];
    if (providers is! List) return const [];
    return providers
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> startOAuth(
    String provider,
    String redirectUri,
  ) async {
    final res = await get(
      '/v1/user/oauth/$provider',
      queryParameters: {'redirect_uri': redirectUri},
    );
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> pollOAuth(String state) async {
    final res = await get(
      '/v1/user/oauth/poll',
      queryParameters: {'state': state},
    );
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> createPaymentOrder({
    required num price,
    String payType = '',
  }) async {
    final res = await post(
      '/v1/payment/create',
      data: {'price': price, if (payType.isNotEmpty) 'pay_type': payType},
    );
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> goPay({
    required String orderCode,
    String payType = '',
    String? payment,
  }) async {
    final res = await post(
      '/v1/payment/gopay',
      data: {
        'order_code': orderCode,
        if (payType.isNotEmpty) 'pay_type': payType,
        if (payment != null && payment.isNotEmpty) 'payment': payment,
      },
    );
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getPaymentOrders() async {
    final res = await get('/v1/payment/orders');
    if (res is! Map) return const <Map<String, dynamic>>[];
    final list = res['list'];
    if (list is! List) return const <Map<String, dynamic>>[];
    return list
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> getPaymentOrderStatus(String orderCode) async {
    final res = await get(
      '/v1/payment/order_status',
      queryParameters: {'order_code': orderCode},
    );
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  static const Set<String> _imageKeys = {
    'vod_pic',
    'vod_pic_thumb',
    'vod_pic_slide',
    'vod_pic_screenshot',
    'image_url',
    'imageUrl',
    'pic',
    'img',
    'cover',
    'poster',
    'avatar',
    'logo',
    'thumb',
    'screenshot',
  };

  dynamic _resolveMediaUrls(dynamic value, [int depth = 0]) {
    // 防御异常/循环引用的接口数据：无限递归会直接卡死 UI 线程（ANR）。
    if (depth > 64) return value;
    if (value is Map) {
      final map = <String, dynamic>{};
      for (final entry in value.entries) {
        final key = entry.key.toString();
        final v = entry.value;
        if (_imageKeys.contains(key) && v is String) {
          map[key] = MobileApi.instance.imageUrl(v);
        } else {
          map[key] = _resolveMediaUrls(v, depth + 1);
        }
      }
      return map;
    }
    if (value is List) {
      return value.map((item) => _resolveMediaUrls(item, depth + 1)).toList();
    }
    return value;
  }

  /// 发送GET请求
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      _syncApiClient();
      final result = await ApiClient.instance.get(path, query: queryParameters);
      return _resolveMediaUrls(result);
    } catch (e) {
      appLog('GET请求失败: $e');
      rethrow;
    }
  }

  /// 发送POST请求
  Future<dynamic> post(String path, {dynamic data}) async {
    try {
      _syncApiClient();
      final result = await ApiClient.instance.post(path, data: data);
      return _resolveMediaUrls(result);
    } catch (e) {
      appLog('POST请求失败: $e');
      rethrow;
    }
  }

  /// 通用 GET/POST 请求：两个方法都可带 query 和 body，参数会自动归并。
  /// 后端所有接口同时支持 GET 与 POST，调用方可任选其一。
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? queryParameters,
    dynamic data,
  }) async {
    final normalized = method.toUpperCase();
    if (normalized == 'GET') {
      final merged = <String, dynamic>{};
      if (queryParameters != null) merged.addAll(queryParameters);
      if (data is Map) {
        data.forEach(
          (key, value) => merged.putIfAbsent(key.toString(), () => value),
        );
      }
      return await get(path, queryParameters: merged.isEmpty ? null : merged);
    }
    if (normalized == 'POST') {
      dynamic body = data;
      if (queryParameters != null && queryParameters.isNotEmpty) {
        if (body is Map) {
          body = Map<String, dynamic>.from(body)..addAll(queryParameters);
        } else {
          body ??= Map<String, dynamic>.from(queryParameters);
        }
      }
      return await post(path, data: body);
    }
    throw Exception('仅支持 GET/POST 请求，收到: $method');
  }

  /// 发送DELETE请求
  Future<dynamic> delete(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      _syncApiClient();
      final response = await _dio.delete(
        path,
        queryParameters: queryParameters,
      );
      return await _handleResponse(response);
    } catch (e) {
      appLog('DELETE请求失败: $e');
      rethrow;
    }
  }

  /// 判断后端响应码是否代表成功。
  ///
  /// Go APP 接口多数用 `code=1`；评论/评分/历史/ watching 等在成功时
  /// 仍返回 `code=0, msg=success`，这里不能把 `code=0` 一律当失败。
  static bool _isSuccessCode(dynamic code, dynamic msg) {
    final int? value = int.tryParse(code?.toString() ?? '');
    if (value == 1 || value == 200) return true;
    if (value == 0) {
      final message = msg?.toString().toLowerCase() ?? '';
      return message == 'success' || message == 'ok';
    }
    return false;
  }

  /// 处理响应
  Future<dynamic> _handleResponse(Response response) async {
    if (response.statusCode != 200) {
      throw Exception('请求失败，状态码: ${response.statusCode}');
    }

    final data = response.data;
    if (data is! Map<String, dynamic>) {
      throw Exception('响应格式错误');
    }

    if (!_isSuccessCode(data['code'], data['msg'])) {
      throw Exception('API错误: [${data['code']}]${data['msg']}');
    }

    // 旧 PHP/api.php 的加密响应：data 是字符串且带 timestamp。
    if (data['data'] is String && data.containsKey('timestamp')) {
      final decryptedData = await decryptApiResponse(
        data['data'] as String,
        data['timestamp'] is int
            ? data['timestamp'] as int
            : int.tryParse(data['timestamp'].toString()) ?? 0,
      );
      if (decryptedData == null) {
        throw Exception('数据解密失败');
      }
      return decryptedData['data'] ?? decryptedData;
    }

    // Go 的 writeAppJSON 把业务数据统一放在 data 里。若 envelope 没有其它
    // 业务字段，就拆包返回 data；writeAppList 这类平铺响应保持原样。
    if (data.containsKey('data') && data['data'] != null) {
      const envelopeKeys = <String>{'code', 'msg', 'data', 'timestamp'};
      final hasBusinessKey = data.keys.any(
        (key) => !envelopeKeys.contains(key),
      );
      if (!hasBusinessKey) return data['data'];
    }

    return data;
  }

  /// 解密API响应
  Future<Map<String, dynamic>?> decryptApiResponse(
    String encryptedData,
    int timestamp,
  ) async {
    try {
      appLog('开始解密数据: $encryptedData');
      appLog('时间戳: $timestamp');

      // 获取加密密钥
      final key = getEncryptKey();
      if (key == null || key.isEmpty) {
        throw Exception('加密密钥未设置');
      }

      // Base64解码
      final Uint8List decodedData = base64Decode(encryptedData);
      appLog('Base64解码后数据长度: ${decodedData.length}');

      // 根据时间戳生成IV (api.php中timestamp是毫秒，这里需要秒)
      final int timestampInSeconds = (timestamp / 1000).floor();
      appLog('时间戳(秒): $timestampInSeconds');
      appLog('哈希输入: $timestampInSeconds');

      final String fullHash = sha256
          .convert(utf8.encode(timestampInSeconds.toString()))
          .toString();
      appLog('完整哈希: $fullHash');

      final String ivString = fullHash.substring(0, 16);
      appLog('IV字符串: $ivString');

      // 确保密钥长度为16字节（AES-128-CBC）
      final String keyString = key.length > 16
          ? key.substring(0, 16)
          : key.padRight(16, '0');
      appLog('16字节密钥: $keyString');

      // 创建AES密钥和IV
      final encrypt.Key aesKey = encrypt.Key.fromUtf8(keyString);
      final encrypt.IV iv = encrypt.IV.fromUtf8(ivString);

      // 输出IV的十六进制表示，便于调试
      appLog(
        'IV: ${ivString.codeUnits.map((e) => e.toRadixString(16).padLeft(2, '0')).join('')}',
      );

      // AES解密
      final encrypt.Encrypter encrypter = encrypt.Encrypter(
        encrypt.AES(aesKey, mode: encrypt.AESMode.cbc),
      );
      final encrypt.Encrypted encrypted = encrypt.Encrypted(decodedData);
      final String decrypted = encrypter.decrypt(encrypted, iv: iv);

      // JSON解码
      final Map<String, dynamic> decryptedData = jsonDecode(decrypted);
      appLog('解密后数据: $decryptedData');
      return decryptedData;
    } catch (e) {
      appLog('解密失败: $e');
      return null;
    }
  }

  /// 获取我的收藏列表（Go: GET /v1/user/favorites）
  Future<Map<String, dynamic>> getFavorites({
    int page = 1,
    int limit = 100,
    int mid = 1,
  }) async {
    final result = await MobileApi.instance.fetchFavorites(
      page: page,
      limit: limit,
      mid: mid,
    );
    return {
      'list': result.items
          .map(
            (item) => <String, dynamic>{
              'favorite_id': item.favoriteId,
              'vod_id': item.vodId,
              'vod_name': item.name,
              'vod_pic': item.pic,
              'vod_remarks': item.remarks,
              'mid': item.mid,
            },
          )
          .toList(),
      'total': result.total,
    };
  }

  /// 按 favorite_id 删除收藏（Go: DELETE /v1/user/favorites/{id}）
  Future<bool> deleteFavorite(int favoriteId) async {
    if (favoriteId <= 0) return false;
    try {
      await ApiClient.instance.delete('/v1/user/favorites/$favoriteId');
      return true;
    } catch (e) {
      appLog('删除收藏失败: $e');
      return false;
    }
  }

  /// 上传头像（Go: POST /v1/user/avatar，multipart 字段名 avatar）
  Future<Map<String, dynamic>> uploadAvatar(String filePath) async {
    _syncApiClient();
    final formData = FormData.fromMap({
      'avatar': await MultipartFile.fromFile(filePath),
    });
    final result = await post('/v1/user/avatar', data: formData);
    if (result is Map<String, dynamic>) return result;
    return {};
  }

  /// 更新昵称/QQ（Go: POST /v1/user/profile）
  Future<Map<String, dynamic>> updateProfile({
    String? nickname,
    String? qq,
  }) async {
    final data = <String, dynamic>{};
    if (nickname != null && nickname.isNotEmpty) data['nickname'] = nickname;
    if (qq != null && qq.isNotEmpty) data['qq'] = qq;
    if (data.isEmpty) return {};
    final result = await post('/v1/user/profile', data: data);
    if (result is Map<String, dynamic>) return result;
    return {};
  }

  // Banner相关API
  // 搜索视频相关API
  Future<dynamic> searchVideos(String keyword) async {
    // 搜索视频数据
    final dynamic result = await get(
      '/v1/search',
      queryParameters: {'keyword': keyword},
    );

    return result;
  }

  // 分类相关API

  /// 获取所有分类列表。
  ///
  /// type_mid: 1=视频, 2=小说, 12=漫画, 13=短剧。
  /// 获取分类下的视频列表
  Future<Map<String, dynamic>> getVideosByType({
    required int typeId,
    int page = 1,
    int limit = 20,
  }) async {
    // 获取分类下的视频数据
    final dynamic result = await get(
      '/v1/classify',
      queryParameters: {'type_id': typeId, 'page': page, 'limit': limit},
    );

    // 检查返回的数据结构
    if (result is Map<String, dynamic>) {
      return result;
    } else {
      // 如果是其他类型，则返回空Map
      appLog('分类视频数据格式不符合预期: $result');
      return {
        'list': [],
        'type': {'type_id': typeId, 'type_name': '', 'type_en': ''},
        'total': 0,
        'page': page,
        'limit': limit,
        'pages': 0,
      };
    }
  }

  // ------------------------------------------------------------------
  // 模块开关 + 小说/漫画/短剧内容接口
  // ------------------------------------------------------------------

  /// 后端 APP 模块开关：vod / drama / live / novel / manga。
  Future<Map<String, dynamic>> getModuleConfig() async {
    try {
      final result = await get('/v1/module_config');
      if (result is Map<String, dynamic>) {
        final raw = result['data'] is Map
            ? Map<String, dynamic>.from(result['data'] as Map)
            : result;
        return raw.map(
          (key, value) => MapEntry(
            key.toString(),
            value == true || value.toString() == '1',
          ),
        );
      }
    } catch (e) {
      appLog('获取模块配置失败: $e');
    }
    return <String, dynamic>{};
  }

  /// 公告列表（后台 idsapp_notice 中已启用的公告）。
  Future<Map<String, dynamic>> getNotices({
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final result = await get(
        '/v1/notice/list',
        queryParameters: {'page': page, 'limit': limit},
      );
      if (result is Map<String, dynamic>) {
        final list = result['list'] is List
            ? result['list'] as List<dynamic>
            : <dynamic>[];
        return {
          'list': list,
          'total':
              int.tryParse(result['total']?.toString() ?? '') ?? list.length,
          'page': int.tryParse(result['page']?.toString() ?? '') ?? page,
          'limit': int.tryParse(result['limit']?.toString() ?? '') ?? limit,
        };
      }
    } catch (e) {
      appLog('获取公告失败: $e');
    }
    return {'list': <dynamic>[], 'total': 0, 'page': page, 'limit': limit};
  }

  /// 公告详情。
  Future<Map<String, dynamic>> getNoticeDetail(int id) async {
    try {
      final result = await get(
        '/v1/notice/detail',
        queryParameters: {'id': id},
      );
      if (result is Map<String, dynamic>) return result;
    } catch (e) {
      appLog('获取公告详情失败: $e');
    }
    return <String, dynamic>{};
  }

  /// 获取弹幕列表（对接后台「基础-弹幕管理」）
  Future<dynamic> getDanmaku(int vodId, {int episodeIndex = 0}) async {
    try {
      return await get(
        '/v1/user/danmaku',
        queryParameters: {'vod_id': vodId, 'episode_index': episodeIndex},
      );
    } catch (e) {
      appLog('获取弹幕失败: $e');
      rethrow;
    }
  }

  /// 发送弹幕（入库后后台弹幕管理可查看/审核）
  Future<dynamic> addDanmaku({
    required int vodId,
    required int episodeIndex,
    required String content,
    String color = '#FFFFFF',
    String position = 'scroll',
    double time = 0,
  }) async {
    try {
      return await post(
        '/v1/user/danmaku',
        data: {
          'vod_id': vodId,
          'episode_index': episodeIndex,
          'content': content,
          'color': color,
          'position': position,
          'time': time,
        },
      );
    } catch (e) {
      appLog('发送弹幕失败: $e');
      rethrow;
    }
  }

  /// 第三方广告位配置（后台「第三方广告」保存的 sdkId 1-4 配置）。
  Future<List<dynamic>> getAdvertConfig() async {
    try {
      final result = await MobileApi.instance.getLegacy('/v1/advert/config');
      if (result is Map<String, dynamic> && result['list'] is List) {
        return result['list'] as List<dynamic>;
      }
    } catch (e) {
      appLog('获取广告配置失败: $e');
    }
    return <dynamic>[];
  }

  /// 统一解析 MacCMS 的 `#` / `$` 分隔播放地址或章节地址。
  List<Map<String, String>> parseEpisodeString(String raw) {
    final result = <Map<String, String>>[];
    final normalized = raw
        .replaceAll('\r', '')
        .replaceAll('\n', '#')
        .replaceAll(r'\/', '/');
    for (final part in normalized.split('#')) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      final sep = trimmed.indexOf('\$');
      if (sep > 0) {
        result.add({
          'name': trimmed.substring(0, sep).trim(),
          'url': trimmed.substring(sep + 1).trim(),
        });
      } else {
        result.add({'name': '第${result.length + 1}集', 'url': trimmed});
      }
    }
    return result;
  }

  /// 把后端 source list（每项含 from/url）展开成扁平分集列表。
  List<Map<String, String>> parseSourceEpisodes(dynamic sources) {
    final result = <Map<String, String>>[];
    if (sources is! List) return result;
    for (final source in sources) {
      if (source is! Map) continue;
      result.addAll(parseEpisodeString(source['url']?.toString() ?? ''));
    }
    return result;
  }

  Future<Map<String, dynamic>> _getContentList(
    String path, {
    int? typeId,
    String? wd,
    int page = 1,
    int limit = 20,
  }) async {
    final result = await get(
      path,
      queryParameters: {
        'page': page,
        'limit': limit,
        if (typeId != null && typeId > 0) 'type_id': typeId,
        if (wd != null && wd.isNotEmpty) 'wd': wd,
      },
    );
    final list = result is List
        ? result
        : (result is Map && result['list'] is List
              ? result['list']
              : <dynamic>[]);
    final total = result is Map
        ? (result['total'] ??
              result['count'] ??
              (list is List ? list.length : 0))
        : (list is List ? list.length : 0);
    return {'list': list, 'total': total, 'page': page, 'limit': limit};
  }

  Future<Map<String, dynamic>> _getContentDetail(
    String path,
    String idKey,
    int id,
  ) async {
    final result = await get(path, queryParameters: {idKey: id});
    if (result is Map<String, dynamic>) return result;
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> getNovelList({
    int typeId = 0,
    String wd = '',
    int page = 1,
    int limit = 20,
  }) => _getContentList(
    '/v1/novel/list',
    typeId: typeId,
    wd: wd,
    page: page,
    limit: limit,
  );

  Future<Map<String, dynamic>> getNovelDetail(int artId) =>
      _getContentDetail('/v1/novel/detail', 'art_id', artId);

  Future<List<Map<String, String>>> getNovelChapters(int artId) async {
    final sources = await getNovelChapterSources(artId);
    return sources.expand((source) => source.asLegacyChapters).toList();
  }

  /// 保留线路分组的小说目录，供「换线路」和目录弹窗使用。
  Future<List<ContentChapterSource>> getNovelChapterSources(
    int artId, {
    Map<String, dynamic>? detail,
  }) async {
    final fromDetail = parseChapterSources(
      detail?['chapter_list'] ?? detail?['art_chapter_list'],
      fallbackUnit: '章',
    );
    if (fromDetail.isNotEmpty) return fromDetail;
    final result = await get(
      '/v1/novel/chapters',
      queryParameters: {'art_id': artId},
    );
    final list = result is Map
        ? (result['list'] ?? result['chapter_list'])
        : null;
    return parseChapterSources(list, fallbackUnit: '章');
  }

  Future<Map<String, dynamic>> getComicList({
    int typeId = 0,
    String wd = '',
    int page = 1,
    int limit = 20,
  }) => _getContentList(
    '/v1/comic/list',
    typeId: typeId,
    wd: wd,
    page: page,
    limit: limit,
  );

  Future<Map<String, dynamic>> getComicDetail(int mangaId) =>
      _getContentDetail('/v1/comic/detail', 'manga_id', mangaId);

  Future<List<Map<String, String>>> getComicChapters(int mangaId) async {
    final sources = await getComicChapterSources(mangaId);
    return sources.expand((source) => source.asLegacyChapters).toList();
  }

  /// 保留线路分组的漫画目录，供「换线路」和目录弹窗使用。
  Future<List<ContentChapterSource>> getComicChapterSources(
    int mangaId, {
    Map<String, dynamic>? detail,
  }) async {
    final fromDetail = parseChapterSources(
      detail?['chapter_list'] ?? detail?['manga_chapter_list'],
      fallbackUnit: '话',
    );
    if (fromDetail.isNotEmpty) return fromDetail;
    final result = await get(
      '/v1/comic/chapters',
      queryParameters: {'manga_id': mangaId},
    );
    final list = result is Map
        ? (result['list'] ?? result['chapter_list'])
        : null;
    return parseChapterSources(list, fallbackUnit: '话');
  }

  Future<Map<String, dynamic>> getDramaList({
    int typeId = 0,
    String wd = '',
    int page = 1,
    int limit = 20,
  }) => _getContentList(
    '/v1/drama/list',
    typeId: typeId,
    wd: wd,
    page: page,
    limit: limit,
  );

  Future<Map<String, dynamic>> getDramaDetail(int vodId) =>
      _getContentDetail('/v1/drama/detail', 'vod_id', vodId);

  /// 短剧详情里的分集列表（兼容 play_list / vod_play_list 两种键名）。
  List<Map<String, String>> dramaEpisodes(Map<String, dynamic> detail) {
    final sources = detail['play_list'] ?? detail['vod_play_list'];
    return parseSourceEpisodes(sources);
  }

  /// 抓取章节正文/网页原始文本，用于小说、漫画章节阅读器。
  ///
  /// dio 对绝对 URL 会直接使用完整地址，不会拼接 baseUrl。
  Future<String> fetchText(String url) => ApiClient.instance.fetchText(url);

  /// 判断播放地址是否为可直接喂给播放器的媒体链接。
  bool isDirectMediaUrl(String url) {
    final lower = url.toLowerCase().split('?').first;
    return lower.endsWith('.mp4') ||
        lower.endsWith('.m3u8') ||
        lower.endsWith('.flv') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.webm');
  }

  /// 短剧/小说/漫画的非直链统一走后端解析。
  Future<String> resolveContentUrl(String rawUrl) async {
    if (isDirectMediaUrl(rawUrl)) return rawUrl;
    try {
      final parsed = await get('/v1/parse', queryParameters: {'url': rawUrl});
      if (parsed is Map) {
        final resolved = parsed['url']?.toString() ?? '';
        if (resolved.isNotEmpty) return resolved;
      }
    } catch (e) {
      appLog('解析播放地址失败，使用原始地址: $e');
    }
    return rawUrl;
  }

  /// 小说/漫画来源的线路编码对应 artsource/mangasource 配置。
  /// 接口地址用 {url} 模板时替换；否则按 MacCMS 解析接口约定追加 url 参数。
  Future<String> resolveReaderUrl(
    String sourceCode,
    String rawUrl, {
    int mid = 2,
  }) async {
    final code = sourceCode.trim();
    if (code.isEmpty || code.toLowerCase() == 'direct') return rawUrl;
    try {
      final result = await get(
        '/v1/parse',
        queryParameters: <String, dynamic>{
          'url': rawUrl,
          'from': code,
          'mid': mid,
        },
      );
      if (result is Map && (result['code'] == 200 || result['code'] == 1)) {
        final content = (result['content'] ?? '').toString().trim();
        if (content.isNotEmpty) return content;
        final resolved = (result['url'] ?? '').toString().trim();
        if (resolved.isNotEmpty) return resolved;
      }
    } catch (e) {
      appLog('调用小说/漫画解析接口失败，使用原始地址: $e');
    }
    return rawUrl;
  }

  /// 获取视频详情
  Future<Map<String, dynamic>> getVideoDetail(int vodId) async {
    try {
      appLog('获取视频详情，ID: $vodId');

      // 获取视频详情数据
      final dynamic result = await MobileApi.instance
          .fetchDetail(vodId)
          .then((detail) => detail.raw);

      // 检查返回的数据结构
      if (result is Map<String, dynamic>) {
        appLog('获取视频详情成功: ${result.keys}');
        return result;
      } else {
        // 如果是其他类型，则抛出异常
        appLog('视频详情数据格式不符合预期: $result');
        throw Exception('视频详情数据格式不符合预期');
      }
    } catch (e) {
      appLog('获取视频详情失败: $e');
      rethrow;
    }
  }

  /// 解析播放地址
  List<Map<String, dynamic>> parsePlayUrl(String playFrom, String playUrl) {
    List<Map<String, dynamic>> result = [];

    try {
      // 解析播放源
      List<String> playFromList = [];
      if (playFrom.isNotEmpty) {
        playFromList = playFrom.split('\$\$\$');
      }

      // 解析播放地址
      List<List<Map<String, String>>> playUrlsList = [];
      if (playUrl.isNotEmpty) {
        // 分割不同播放源的地址
        final List<String> playUrlsBySource = playUrl.split('\$\$\$');

        // 处理每个播放源的地址
        for (var i = 0; i < playUrlsBySource.length; i++) {
          final String sourceUrl = playUrlsBySource[i];
          final List<Map<String, String>> episodes = [];

          // 分割每一集
          final List<String> episodeItems = sourceUrl.split('#');

          for (var episodeItem in episodeItems) {
            // 分割集数名称和URL
            final List<String> parts = episodeItem.split('\$');
            if (parts.length == 2) {
              episodes.add({
                'name': parts[0],
                'url': parts[1].replaceAll(r'\/', '/'),
              });
            }
          }

          playUrlsList.add(episodes);
        }
      }

      // 组装结果
      for (var i = 0; i < playFromList.length; i++) {
        if (i < playUrlsList.length) {
          result.add({'source': playFromList[i], 'episodes': playUrlsList[i]});
        }
      }

      return result;
    } catch (e) {
      appLog('解析播放地址失败: $e');
      return [];
    }
  }

  /// 获取视频评论列表
  Future<Map<String, dynamic>> getVideoComments(
    int vodId, {
    int page = 1,
    int limit = 20,
    int mid = 1,
  }) async {
    try {
      // 构建请求参数
      final Map<String, dynamic> params = {
        'vod_id': vodId,
        'page': page,
        'limit': limit,
        'mid': mid,
      };

      // 调用API获取评论列表
      final response = await get(
        '/v1/comment/getComments',
        queryParameters: params,
      );

      // 解析响应数据
      if (response is Map<String, dynamic> && response['code'] == 0) {
        return {
          'code': 0,
          'msg': 'success',
          'total': response['total'] ?? 0,
          'list': response['list'] ?? [],
          'page': response['page'] ?? 1,
          'pages': response['pages'] ?? 1,
        };
      } else {
        return {
          'code': response['code'] ?? 1001,
          'msg': response['msg'] ?? '获取评论失败',
          'list': [],
        };
      }
    } catch (e) {
      appLog('获取评论列表异常: $e');
      return {'code': 5001, 'msg': '获取评论列表异常: ${e.toString()}', 'list': []};
    }
  }

  /// 发表评论
  Future<Map<String, dynamic>> addComment(
    int vodId,
    String content, {
    int pid = 0,
    int mid = 1,
  }) async {
    try {
      // 构建请求参数
      final Map<String, dynamic> params = {
        'vod_id': vodId,
        'content': content,
        'pid': pid,
        'mid': mid,
        // Go 端从 token 解析 user_id，不再信任请求里的 user_id。
        'user_name':
            UserStore().user?.nickname ?? UserStore().user?.username ?? '',
      };

      // 调用API发表评论
      final response = await post('/v1/comment/addComment', data: params);

      // writeAppJSON 的 data 会被 _handleResponse 拆包，直接看 comment_id。
      if (response is Map &&
          (response['comment_id'] != null || response['code'] == 0)) {
        return {
          'code': 0,
          'msg': 'success',
          'data': response is Map<String, dynamic>
              ? Map<String, dynamic>.from(response)
              : <String, dynamic>{},
        };
      }
      return {
        'code': response is Map ? (response['code'] ?? 1002) : 1002,
        'msg': response is Map ? (response['msg'] ?? '发表评论失败') : '发表评论失败',
      };
    } catch (e) {
      appLog('发表评论异常: $e');
      return {'code': 5002, 'msg': '发表评论异常: ${e.toString()}'};
    }
  }

  /// 点赞评论
  Future<Map<String, dynamic>> likeComment(int commentId) async {
    try {
      // 构建请求参数
      final Map<String, dynamic> params = {'comment_id': commentId};

      // 调用API点赞评论
      final response = await post('/v1/comment/likeComment', data: params);

      // 解析响应数据
      if (response is Map<String, dynamic> && response['code'] == 0) {
        return {'code': 0, 'msg': 'success', 'data': response['data'] ?? {}};
      } else {
        return {
          'code': response['code'] ?? 1003,
          'msg': response['msg'] ?? '点赞失败',
        };
      }
    } catch (e) {
      appLog('点赞评论异常: $e');
      return {'code': 5003, 'msg': '点赞评论异常: ${e.toString()}'};
    }
  }

  /// 删除评论
  Future<Map<String, dynamic>> deleteComment(int commentId) async {
    try {
      // 构建请求参数
      final Map<String, dynamic> params = {'comment_id': commentId};

      // 调用API删除评论
      final response = await post('/v1/comment/deleteComment', data: params);

      // 解析响应数据
      if (response is Map<String, dynamic> && response['code'] == 0) {
        return {'code': 0, 'msg': 'success'};
      } else {
        return {
          'code': response['code'] ?? 1004,
          'msg': response['msg'] ?? '删除评论失败',
        };
      }
    } catch (e) {
      appLog('删除评论异常: $e');
      return {'code': 5004, 'msg': '删除评论异常: ${e.toString()}'};
    }
  }

  /// 模拟获取评论数据（当后端API未就绪时使用）
  Future<Map<String, dynamic>> getMockComments(
    int vodId, {
    int page = 1,
    int limit = 20,
  }) async {
    // 延迟500ms模拟网络请求
    await Future.delayed(Duration(milliseconds: 500));

    // 模拟评论数据
    final List<Map<String, dynamic>> mockComments = [
      {
        'comment_id': 1,
        'comment_mid': 1,
        'comment_rid': vodId,
        'comment_pid': 0,
        'user_id': 1,
        'comment_status': 1,
        'comment_name': '站长',
        'comment_time':
            DateTime.now().subtract(Duration(days: 2)).millisecondsSinceEpoch ~/
            1000,
        'comment_content': '这部番剧真的很好看，推荐大家观看！',
        'comment_up': 42,
        'comment_down': 0,
        'comment_reply': 2,
        'user_portrait': '',
        'replies': [
          {
            'comment_id': 3,
            'comment_mid': 1,
            'comment_rid': vodId,
            'comment_pid': 1,
            'user_id': 2,
            'comment_status': 1,
            'comment_name': '动漫迷',
            'comment_time':
                DateTime.now()
                    .subtract(Duration(days: 1, hours: 12))
                    .millisecondsSinceEpoch ~/
                1000,
            'comment_content': '同意，画面和剧情都很棒！',
            'comment_up': 15,
            'comment_down': 0,
            'comment_reply': 0,
            'user_portrait': '',
          },
          {
            'comment_id': 4,
            'comment_mid': 1,
            'comment_rid': vodId,
            'comment_pid': 1,
            'user_id': 3,
            'comment_status': 1,
            'comment_name': '二次元控',
            'comment_time':
                DateTime.now()
                    .subtract(Duration(hours: 18))
                    .millisecondsSinceEpoch ~/
                1000,
            'comment_content': '我已经看了三遍了，每次都有新发现',
            'comment_up': 8,
            'comment_down': 0,
            'comment_reply': 0,
            'user_portrait': '',
          },
        ],
      },
      {
        'comment_id': 2,
        'comment_mid': 1,
        'comment_rid': vodId,
        'comment_pid': 0,
        'user_id': 4,
        'comment_status': 1,
        'comment_name': '路人甲',
        'comment_time':
            DateTime.now().subtract(Duration(days: 1)).millisecondsSinceEpoch ~/
            1000,
        'comment_content': '剧情发展有点慢，但是人物刻画很细腻',
        'comment_up': 18,
        'comment_down': 2,
        'comment_reply': 0,
        'user_portrait': '',
        'replies': [],
      },
      {
        'comment_id': 5,
        'comment_mid': 1,
        'comment_rid': vodId,
        'comment_pid': 0,
        'user_id': 5,
        'comment_status': 1,
        'comment_name': '番剧爱好者',
        'comment_time':
            DateTime.now()
                .subtract(Duration(hours: 6))
                .millisecondsSinceEpoch ~/
            1000,
        'comment_content': '音乐配得真好，尤其是高潮部分的背景音乐',
        'comment_up': 27,
        'comment_down': 0,
        'comment_reply': 0,
        'user_portrait': '',
        'replies': [],
      },
      {
        'comment_id': 6,
        'comment_mid': 1,
        'comment_rid': vodId,
        'comment_pid': 0,
        'user_id': 6,
        'comment_status': 1,
        'comment_name': '动漫迷小王',
        'comment_time':
            DateTime.now()
                .subtract(Duration(hours: 3))
                .millisecondsSinceEpoch ~/
            1000,
        'comment_content': '期待下一集，希望能快点更新',
        'comment_up': 12,
        'comment_down': 0,
        'comment_reply': 0,
        'user_portrait': '',
        'replies': [],
      },
    ];

    // 返回模拟数据
    return {
      'code': 0,
      'msg': 'success',
      'total': mockComments.length,
      'list': mockComments,
      'page': page,
      'pages': 1,
    };
  }

  /// 获取视频平均分
  Future<dynamic> getScoreAverage(int vodId) async {
    try {
      final result = await get(
        '/v1/score/average',
        queryParameters: {'vod_id': vodId},
      );
      return result;
    } catch (e) {
      appLog('获取平均分失败: $e');
      rethrow;
    }
  }

  /// 获取评分详情
  Future<dynamic> getScoreDetails(int vodId) async {
    try {
      final result = await get(
        '/v1/score/details',
        queryParameters: {'vod_id': vodId},
      );
      return result;
    } catch (e) {
      appLog('获取评分详情失败: $e');
      rethrow;
    }
  }

  /// 新增评分
  Future<dynamic> addScore({
    required int vodId,
    required String username,
    required double score,
    String? comment,
  }) async {
    try {
      final data = {
        'vod_id': vodId,
        'username': username,
        'score': score,
        'comment': ?comment,
      };
      final result = await post('/v1/score/add', data: data);
      return result;
    } catch (e) {
      appLog('新增评分失败: $e');
      rethrow;
    }
  }

  /// 影评列表（评分内容保存在 comment_score > 0 的评论行）
  Future<dynamic> getScoreReviews(
    int vodId, {
    int page = 1,
    int limit = 20,
  }) async {
    try {
      return await get(
        '/v1/score/list',
        queryParameters: {'vod_id': vodId, 'page': page, 'limit': limit},
      );
    } catch (e) {
      appLog('获取影评列表失败: $e');
      rethrow;
    }
  }

  /// 影评点赞。后端沿用评论点赞接口，同时兼容 review_id/comment_id。
  Future<dynamic> likeScoreReview(int reviewId) async {
    try {
      return await post(
        '/v1/score/like',
        data: {'review_id': reviewId, 'comment_id': reviewId},
      );
    } catch (e) {
      appLog('影评点赞失败: $e');
      rethrow;
    }
  }

  /// 影评举报（不支持子回复，也不产生评论回复）
  Future<dynamic> reportScoreReview(int reviewId) async {
    try {
      return await post('/v1/score/report', data: {'review_id': reviewId});
    } catch (e) {
      appLog('影评举报失败: $e');
      rethrow;
    }
  }

  /// 注册页配置：后端是否开启邮箱/短信验证注册。
  Future<dynamic> getRegisterConfig() async {
    try {
      return await get('/v1/user/register_config');
    } catch (e) {
      appLog('获取注册配置失败: $e');
      rethrow;
    }
  }

  /// 发送注册验证码。ac: email | phone
  Future<dynamic> sendRegisterCode({
    required String ac,
    required String to,
  }) async {
    try {
      return await post('/v1/user/send_code', data: {'ac': ac, 'to': to});
    } catch (e) {
      appLog('发送验证码失败: $e');
      rethrow;
    }
  }

  /// TV 扫码登录：TV 创建票据，二维码只包含 ticket，secret 仅 TV 自己保存。
  Future<Map<String, dynamic>> createTvLoginTicket({
    String? clientId,
    String? deviceName,
  }) async {
    final res = await post(
      '/v1/tv/ticket/create',
      data: {
        if (clientId != null && clientId.isNotEmpty) 'client_id': clientId,
        if (deviceName != null && deviceName.isNotEmpty)
          'device_name': deviceName,
      },
    );
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// TV 轮询票据状态；确认后原子消费票据并返回可访问用户接口的 token。
  Future<Map<String, dynamic>> getTvLoginTicketStatus({
    required String ticket,
    required String secret,
  }) async {
    final res = await post(
      '/v1/tv/ticket/status',
      data: {'ticket': ticket, 'secret': secret},
    );
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// 手机扫码后读取设备信息，确认前展示。
  Future<Map<String, dynamic>> getTvLoginTicketDetail(String ticket) async {
    final res = await get(
      '/v1/tv/ticket/detail',
      queryParameters: {'ticket': ticket},
    );
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// 手机登录态确认 TV 登录请求。
  Future<Map<String, dynamic>> confirmTvLoginTicket(String ticket) async {
    final res = await post('/v1/tv/ticket/confirm', data: {'ticket': ticket});
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  /// 任务中心数据：积分、签到状态、任务列表、签到里程碑。
  Future<dynamic> getTaskCenter() async {
    return await get('/v1/task/list');
  }

  /// 每日签到。
  Future<dynamic> signIn() async {
    return await post('/v1/task/sign');
  }

  /// 领取任务奖励。
  Future<dynamic> claimTask(int taskId) async {
    return await post('/v1/task/claim', data: {'task_id': taskId});
  }

  /// 领取签到里程碑奖励。
  Future<dynamic> claimMilestone(int milestoneId) async {
    return await post(
      '/v1/task/claim_milestone',
      data: {'milestone_id': milestoneId},
    );
  }

  /// 上报任务进度（watch_vod / share_vod / post_comment）。
  Future<dynamic> reportTask(String action) async {
    return await post('/v1/task/report', data: {'task_action': action});
  }

  /// 用户注册
  Future<dynamic> registerUser({
    required String username,
    required String password,
    required String nickname,
    String email = '',
    String phone = '',
    String code = '',
  }) async {
    try {
      final data = {
        'username': username,
        'password': password,
        'nickname': nickname,
        'email': email,
        'phone': phone,
        'code': code,
      };
      final result = await post('/v1/user/register', data: data);
      return result;
    } catch (e) {
      appLog('注册失败: $e');
      rethrow;
    }
  }

  /// 获取云端观看历史
  Future<Map<String, dynamic>> getCloudHistory({
    int page = 1,
    int limit = 20,
    int mid = 1,
  }) async {
    final response = await get(
      '/v1/user/history',
      queryParameters: {'page': page, 'limit': limit, 'mid': mid},
    );
    return response;
  }

  /// 添加云端观看历史
  Future<Map<String, dynamic>> addCloudHistory({
    required int vodId,
    int mid = 1,
    int? episodeIndex,
    String? playSource,
    int? playProgress,
    int? playDuration,
  }) async {
    final params = {
      'vod_id': vodId,
      'mid': mid,
      'episode_index': ?episodeIndex,
      'play_source': ?playSource,
      'play_progress': ?playProgress,
      'play_duration': ?playDuration,
    };
    final response = await post('/v1/user/history', data: params);
    return response;
  }

  /// 删除单个历史记录
  ///
  /// Go 端路径参数是 `ulog_id`，不是 vod_id。
  Future<bool> deleteHistoryItem(String historyId) async {
    if (historyId.isEmpty) return false;
    try {
      await delete('/v1/user/history/$historyId');
      return true;
    } catch (e) {
      appLog('删除单个历史记录失败: $e');
      return false;
    }
  }

  /// 删除全部历史记录。传入 mid 时只删除对应模块，避免影响其他分类。
  Future<bool> deleteAllHistory({int? mid}) async {
    try {
      final query = mid == null ? '' : '?mid=$mid';
      await delete('/v1/user/history/all$query');
      return true;
    } catch (e) {
      appLog('删除全部历史记录失败: $e');
      return false;
    }
  }

  /// 获取直播分类
  Future<List<Map<String, dynamic>>> getLiveCategories() async {
    final result = await get('/v1/live/category');
    final list = result is Map ? result['list'] : null;
    if (list is List) {
      return list
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return <Map<String, dynamic>>[];
  }

  /// 获取直播频道列表
  Future<Map<String, dynamic>> getLiveList({
    int page = 1,
    int limit = 20,
    int cateId = 0,
    String name = '',
  }) async {
    final result = await get(
      '/v1/live/list',
      queryParameters: {
        'page': page,
        'limit': limit,
        if (cateId > 0) 'cate_id': cateId,
        if (name.trim().isNotEmpty) 'name': name.trim(),
      },
    );
    if (result is! Map) {
      return {'list': <dynamic>[], 'total': 0, 'page': page, 'pages': 0};
    }
    final list = result['list'];
    return {
      'list': list is List ? list : <dynamic>[],
      'total': int.tryParse(result['total']?.toString() ?? '') ?? 0,
      'page': int.tryParse(result['page']?.toString() ?? '') ?? page,
      'pages': int.tryParse(result['pages']?.toString() ?? '') ?? 0,
    };
  }

  /// 获取节目表
  Future<Map<String, List<dynamic>>> getSchedule() async {
    final result = await get('/v1/schedule');
    if (result is Map && result['schedule'] is Map) {
      final schedule = result['schedule'] as Map;
      return schedule.map(
        (k, v) => MapEntry(
          k.toString(),
          v is List ? List<dynamic>.from(v) : <dynamic>[],
        ),
      );
    }
    return {};
  }

  /// 获取正在观看人数
  Future<int?> getWatchingCount(int vodId) async {
    try {
      // Go 路由是 POST /v1/user/watching。
      final result = await post('/v1/user/watching', data: {'vod_id': vodId});
      if (result is Map && result['watching_count'] != null) {
        return int.tryParse(result['watching_count'].toString());
      }
      return null;
    } catch (e) {
      appLog('获取正在观看人数失败: $e');
      return null;
    }
  }

  /// 查询视频是否已点赞
  Future<bool> isVideoLiked(int vodId, {int mid = 1}) async {
    try {
      return await MobileApi.instance.isLiked(vodId);
    } catch (e) {
      appLog('查询视频点赞状态失败: $e');
      return false;
    }
  }

  /// 点赞/取消点赞视频
  Future<Map<String, dynamic>> likeVideo(
    int vodId,
    bool like, {
    int mid = 1,
  }) async {
    try {
      await MobileApi.instance.toggleLike(vodId: vodId, like: like);
      return {'zan': like};
    } catch (e) {
      appLog('视频点赞/取消点赞失败: $e');
      return {'zan': false, 'vod_up': 0};
    }
  }

  /// 查询视频是否已收藏
  Future<bool> isVideoFavorited(int vodId, {int mid = 1}) async {
    try {
      return await MobileApi.instance.isFavorite(vodId, mid: mid);
    } catch (e) {
      appLog('查询视频收藏状态失败: $e');
      return false;
    }
  }

  /// 添加收藏
  Future<bool> addVideoFavorite(int vodId, {int mid = 1}) async {
    try {
      await MobileApi.instance.toggleFavorite(
        vodId: vodId,
        favorite: true,
        mid: mid,
      );
      return true;
    } catch (e) {
      appLog('添加收藏失败: $e');
      return false;
    }
  }

  /// 取消收藏
  Future<bool> removeVideoFavorite(int vodId, {int mid = 1}) async {
    try {
      await MobileApi.instance.toggleFavorite(
        vodId: vodId,
        favorite: false,
        mid: mid,
      );
      return true;
    } catch (e) {
      appLog('取消收藏失败: $e');
      return false;
    }
  }
}

/// 评论区组件
class CommentSection extends StatefulWidget {
  final int vodId;

  /// 内容模型：1=视频，13=短剧。默认保持旧调用的视频行为。
  final int mid;

  const CommentSection({super.key, required this.vodId, this.mid = 1});

  @override
  State<CommentSection> createState() => _CommentSectionState();
}

class _CommentSectionState extends State<CommentSection> {
  final OvoApiManager _apiManager = OvoApiManager();
  final TextEditingController _commentController = TextEditingController();

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  List<dynamic> _commentList = [];
  int _currentPage = 1;

  // 展开回复的评论ID
  int? _expandedCommentId;

  @override
  void initState() {
    super.initState();
    _fetchComments();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  /// 获取评论列表
  Future<void> _fetchComments({bool refresh = false}) async {
    if (refresh) {
      setState(() {
        _currentPage = 1;
      });
    }

    try {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });

      // 调用真实评论接口（Go: GET /v1/comment/getComments）
      final result = await _apiManager.getVideoComments(
        widget.vodId,
        page: _currentPage,
        mid: widget.mid,
      );
      if (!mounted) return;

      if (result['code'] == 0) {
        setState(() {
          _commentList = result['list'] as List<dynamic>;
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = result['msg'] as String;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = '获取评论失败: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  /// 发表评论
  Future<void> _submitComment({int pid = 0}) async {
    final String content = _commentController.text.trim();
    if (content.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('评论内容不能为空')));
      return;
    }
    if (!mounted) return;

    try {
      setState(() {
        _isSubmitting = true;
      });

      // 调用评论服务发表评论
      final result = await _apiManager.addComment(
        widget.vodId,
        content,
        pid: pid,
        mid: widget.mid,
      );
      if (!mounted) return;

      if (result['code'] == 0) {
        // 清空输入框
        _commentController.clear();

        // 刷新评论列表
        _fetchComments(refresh: true);

        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('评论发表成功')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['msg'] as String),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('发表评论失败: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  /// 点赞评论
  Future<void> _likeComment(int commentId, int index) async {
    try {
      // 调用评论服务点赞评论
      final result = await _apiManager.likeComment(commentId);
      if (!mounted) return;

      if (result['code'] == 0) {
        // 更新本地评论数据
        setState(() {
          _commentList[index]['comment_up'] =
              (_commentList[index]['comment_up'] as int) + 1;
        });

        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('点赞成功')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['msg'] as String),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('点赞失败: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// 切换回复展开状态
  void _toggleReplies(int commentId) {
    setState(() {
      if (_expandedCommentId == commentId) {
        _expandedCommentId = null;
      } else {
        _expandedCommentId = commentId;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: Colors.pink));
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, color: Colors.red, size: 48),
            SizedBox(height: 16),
            Text(
              _errorMessage!,
              style: TextStyle(color: Colors.black87),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _fetchComments(refresh: true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.pink),
              child: Text('重试'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        // 评论列表
        Expanded(
          child: _commentList.isEmpty
              ? _buildEmptyComments()
              : _buildCommentList(),
        ),

        // 评论输入框
        _buildCommentInput(),
      ],
    );
  }

  /// 构建空评论提示
  Widget _buildEmptyComments() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.chat_bubble_outline, color: Colors.grey, size: 48),
          SizedBox(height: 16),
          Text('暂无评论，快来发表你的看法吧', style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  /// 构建评论列表
  Widget _buildCommentList() {
    return RefreshIndicator(
      onRefresh: () => _fetchComments(refresh: true),
      color: Colors.pink,
      child: ListView.separated(
        padding: EdgeInsets.all(16),
        itemCount: _commentList.length,
        separatorBuilder: (context, index) => Divider(height: 32),
        itemBuilder: (context, index) {
          final comment = _commentList[index];

          final int commentId = comment['comment_id'] as int;
          final String userName = comment['comment_name'] as String;
          final String content = comment['comment_content'] as String;
          final int timestamp = comment['comment_time'] as int;
          final int upCount = comment['comment_up'] as int;
          final int replyCount = comment['comment_reply'] as int;
          final List<dynamic> replies = comment['replies'] as List<dynamic>;

          // 将时间戳转换为日期
          final DateTime commentDate = DateTime.fromMillisecondsSinceEpoch(
            timestamp * 1000,
          );
          final String formattedDate =
              '${commentDate.year}-${commentDate.month.toString().padLeft(2, '0')}-${commentDate.day.toString().padLeft(2, '0')}';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 主评论
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 用户头像
                  CircleAvatar(
                    backgroundColor: Colors.grey.shade200,
                    child: Text(
                      userName.isNotEmpty ? userName[0].toUpperCase() : '?',
                      style: TextStyle(color: Colors.black87),
                    ),
                  ),
                  SizedBox(width: 12),

                  // 评论内容
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 用户名和日期
                        Row(
                          children: [
                            Text(
                              userName,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: Colors.black87,
                              ),
                            ),
                            Spacer(),
                            Text(
                              formattedDate,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 4),

                        // 评论内容
                        Text(
                          content,
                          style: TextStyle(fontSize: 14, color: Colors.black87),
                        ),
                        SizedBox(height: 8),

                        // 操作按钮
                        Row(
                          children: [
                            // 点赞按钮
                            GestureDetector(
                              onTap: () => _likeComment(commentId, index),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.thumb_up_outlined,
                                    size: 16,
                                    color: Colors.grey,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    upCount.toString(),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: 16),

                            // 回复按钮
                            GestureDetector(
                              onTap: () {
                                // 显示回复对话框
                                _showReplyDialog(commentId, userName);
                              },
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.reply,
                                    size: 16,
                                    color: Colors.grey,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    '回复',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // 回复列表
              if (replyCount > 0) ...[
                SizedBox(height: 12),
                GestureDetector(
                  onTap: () => _toggleReplies(commentId),
                  child: Container(
                    padding: EdgeInsets.symmetric(vertical: 4, horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _expandedCommentId == commentId
                          ? '收起 $replyCount 条回复'
                          : '查看 $replyCount 条回复',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ),

                // 展开的回复列表
                if (_expandedCommentId == commentId) ...[
                  SizedBox(height: 12),
                  ...replies.map((reply) {
                    final String replyUserName =
                        reply['comment_name'] as String;
                    final String replyContent =
                        reply['comment_content'] as String;
                    final int replyTimestamp = reply['comment_time'] as int;
                    final int replyUpCount = reply['comment_up'] as int;

                    // 将时间戳转换为日期
                    final DateTime replyDate =
                        DateTime.fromMillisecondsSinceEpoch(
                          replyTimestamp * 1000,
                        );
                    final String formattedReplyDate =
                        '${replyDate.year}-${replyDate.month.toString().padLeft(2, '0')}-${replyDate.day.toString().padLeft(2, '0')}';

                    return Padding(
                      padding: EdgeInsets.only(left: 40, top: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 用户头像
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: Colors.grey.shade200,
                            child: Text(
                              replyUserName.isNotEmpty
                                  ? replyUserName[0].toUpperCase()
                                  : '?',
                              style: TextStyle(
                                color: Colors.black87,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          SizedBox(width: 8),

                          // 回复内容
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // 用户名和日期
                                Row(
                                  children: [
                                    Text(
                                      replyUserName,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    Spacer(),
                                    Text(
                                      formattedReplyDate,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: 2),

                                // 回复内容
                                Text(
                                  replyContent,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.black87,
                                  ),
                                ),
                                SizedBox(height: 4),

                                // 点赞按钮
                                Row(
                                  children: [
                                    Icon(
                                      Icons.thumb_up_outlined,
                                      size: 12,
                                      color: Colors.grey,
                                    ),
                                    SizedBox(width: 2),
                                    Text(
                                      replyUpCount.toString(),
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ],
          );
        },
      ),
    );
  }

  /// 构建评论输入框
  Widget _buildCommentInput() {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          // 输入框
          Expanded(
            child: TextField(
              controller: _commentController,
              decoration: InputDecoration(
                hintText: '发表你的评论...',
                hintStyle: TextStyle(color: Colors.grey),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: Colors.grey.shade100,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
              ),
              maxLines: 1,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _submitComment(),
            ),
          ),
          SizedBox(width: 8),

          // 发送按钮
          ElevatedButton(
            onPressed: _isSubmitting ? null : () => _submitComment(),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.pink,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: _isSubmitting
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text('发送'),
          ),
        ],
      ),
    );
  }

  /// 显示回复对话框
  void _showReplyDialog(int commentId, String userName) {
    final TextEditingController replyController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('回复 @$userName'),
        content: TextField(
          controller: replyController,
          decoration: InputDecoration(
            hintText: '输入回复内容...',
            border: OutlineInputBorder(),
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              final String content = replyController.text.trim();
              if (content.isNotEmpty) {
                Navigator.pop(context);
                // 发表回复
                _apiManager
                    .addComment(
                      widget.vodId,
                      content,
                      pid: commentId,
                      mid: widget.mid,
                    )
                    .then((_) {
                      // 刷新评论列表
                      _fetchComments(refresh: true);
                    });
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.pink),
            child: Text('回复'),
          ),
        ],
      ),
    );
  }
}

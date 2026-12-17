import 'dart:convert';

import 'package:dio/dio.dart';

import '../app_storage.dart';
import '../vpn_guard.dart';

/// 接口异常。`code` 为后端业务码。
class ApiException implements Exception {
  ApiException(this.message, {this.code});

  final String message;
  final int? code;

  bool get needLogin => code == 1001 || code == 401;

  @override
  String toString() => message;
}

/// maccms-go APP 接口客户端。
///
/// 后端响应统一为 `{code, msg, data}` 或 `{code, msg, list, total, ...}`：
/// - `code == 1 / 200`，或 `code == 0 && msg == success/ok` 视为成功；
/// - `data` 是唯一业务字段时自动拆包；
/// - 其余情况原样返回（分页、解析接口等）。
class ApiClient {
  ApiClient._() {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppStorage.instance.apiBase,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 25),
        sendTimeout: const Duration(seconds: 15),
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (VpnGuard.enabled && VpnGuard.vpnActive.value) {
            options.headers['X-Network-Vpn'] = '1';
          }
          handler.next(options);
        },
      ),
    );
  }

  static final ApiClient instance = ApiClient._();

  late final Dio _dio;
  String? _token;
  String? get token => _token;

  String get baseUrl => _dio.options.baseUrl;

  /// 站点根地址（不含 `/api`），用于拼接相对资源路径。
  Uri get _origin {
    final uri = Uri.parse(baseUrl);
    return Uri(scheme: uri.scheme, host: uri.host, port: uri.port);
  }

  void setToken(String? token) {
    _token = (token == null || token.isEmpty) ? null : token;
  }

  void clearToken() => setToken(null);

  void setBaseUrl(String value) {
    final normalized = value.trim().replaceAll(RegExp(r'/+$'), '');
    if (normalized.isEmpty) return;
    _dio.options.baseUrl = normalized;
  }

  /// 把服务端相对路径补成绝对 URL。
  ///
  /// 默认不走后端图片代理：maccms-go 的 `/v1/image` 默认只允许请求 host，
  /// 直接代理外链会导致封面被拒绝。外链图片直接返回绝对 URL；同 host 的
  /// 相对路径补成绝对 URL。需要绕过防盗链时可显式传 `proxy: true`（要求
  /// 后端配置允许该 host）。
  String imageUrl(String? raw, {bool proxy = false}) {
    final value = (raw ?? '').trim().replaceAll(r'\/', '/');
    if (value.isEmpty) return '';
    if (value.startsWith('data:') || value.startsWith('file:')) return value;

    Uri? uri = Uri.tryParse(value);
    if (uri == null) return value;

    if (!uri.hasScheme) {
      if (value.startsWith('//')) {
        uri = Uri.parse('${_origin.scheme}:$value');
      } else {
        var path = value.startsWith('/') ? value : '/$value';
        // 后台上传的头像/默认头像常存为 upload/... 或 /upload/...，实际静态目录在 /static 下
        if (path.startsWith('/upload/')) {
          path = '/static$path';
        }
        uri = _origin.replace(path: path);
      }
    } else {
      // 兼容同源 /upload/...（缺少 /static 前缀）
      if (uri.host == _origin.host && uri.path.startsWith('/upload/')) {
        uri = uri.replace(path: '/static${uri.path}');
      }
    }

    if (!uri.hasScheme || uri.host.isEmpty) return uri.toString();

    final sameHost = uri.host == _origin.host;
    if (!proxy || sameHost) return uri.toString();

    final apiUri = Uri.parse(baseUrl);
    final proxyUri = apiUri.replace(
      path: '${apiUri.path.replaceAll(RegExp(r'/+$'), '')}/v1/image',
      queryParameters: {'url': uri.toString()},
    );
    return proxyUri.toString();
  }

  Options _options() {
    return Options(
      headers: {
        if (_token != null) 'Authorization': 'Bearer $_token',
        if (_token != null) 'X-User-Token': _token,
      },
      responseType: ResponseType.json,
    );
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    try {
      final response = await _dio.get(
        path,
        queryParameters: query,
        options: _options(),
      );
      return _unwrap(response);
    } on DioException catch (error) {
      throw _dioError(error);
    }
  }

  Future<dynamic> post(String path, {dynamic data}) async {
    try {
      final response = await _dio.post(path, data: data, options: _options());
      return _unwrap(response);
    } on DioException catch (error) {
      throw _dioError(error);
    }
  }

  Future<dynamic> delete(String path, {Map<String, dynamic>? query}) async {
    try {
      final response = await _dio.delete(
        path,
        queryParameters: query,
        options: _options(),
      );
      return _unwrap(response);
    } on DioException catch (error) {
      throw _dioError(error);
    }
  }

  /// 把相对资源地址补成绝对 URL（不做图片代理）。
  String resolveUrl(String? raw) {
    final value = (raw ?? '').trim().replaceAll(r'\/', '/');
    if (value.isEmpty) return '';
    final uri = Uri.tryParse(value);
    if (uri == null) return value;
    if (uri.hasScheme) return uri.toString();
    if (value.startsWith('//')) return '${_origin.scheme}:$value';
    final path = value.startsWith('/') ? value : '/$value';
    return _origin.replace(path: path).toString();
  }

  /// 拉取纯文本 / HTML（小说正文等）。失败时抛出 [ApiException]。
  Future<String> fetchText(String url) async {
    final target = resolveUrl(url);
    if (target.isEmpty) return '';
    try {
      final response = await _dio.get<String>(
        target,
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            if (_token != null) 'Authorization': 'Bearer $_token',
            if (_token != null) 'X-User-Token': _token,
          },
        ),
      );
      final body = response.data;
      if (body == null) return '';
      return body;
    } on DioException catch (error) {
      throw _dioError(error);
    }
  }

  dynamic _unwrap(Response<dynamic> response) {
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw ApiException('请求失败（HTTP $status）', code: status);
    }

    dynamic body = response.data;
    if (body is String && body.trim().isNotEmpty) {
      try {
        body = jsonDecode(body);
      } catch (_) {
        throw ApiException('响应格式异常');
      }
    }
    if (body is! Map) {
      throw ApiException('响应格式异常');
    }

    final data = _stringKeyed(body);
    final code = int.tryParse('${data['code']}');
    final msg = '${data['msg'] ?? ''}'.trim();
    final lower = msg.toLowerCase();
    final ok =
        code == 1 ||
        code == 200 ||
        (code == 0 && (lower == 'success' || lower == 'ok'));
    if (!ok) {
      throw ApiException(msg.isEmpty ? '请求失败（code: $code）' : msg, code: code);
    }

    if (data['data'] != null) {
      const envelope = {'code', 'msg', 'data', 'timestamp'};
      final hasBusinessKey = data.keys.any((key) => !envelope.contains(key));
      if (!hasBusinessKey) return data['data'];
    }
    return data;
  }

  ApiException _dioError(DioException error) {
    final type = error.type;
    if (type == DioExceptionType.connectionTimeout ||
        type == DioExceptionType.receiveTimeout ||
        type == DioExceptionType.sendTimeout) {
      return ApiException('网络连接超时，请稍后重试');
    }
    if (type == DioExceptionType.connectionError) {
      return ApiException('无法连接服务器，请检查网络或接口地址');
    }
    final status = error.response?.statusCode;
    if (status != null && status >= 400) {
      return ApiException('请求失败（HTTP $status）', code: status);
    }
    return ApiException('网络请求失败：${error.message ?? '未知错误'}');
  }

  static Map<String, dynamic> _stringKeyed(Map<dynamic, dynamic> value) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
}

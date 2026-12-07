import 'package:http/http.dart' as http;

import '../mobile/core/api/mobile_api.dart';

class PcResolvedPlay {
  const PcResolvedPlay({required this.url, required this.headers});
  final String url;
  final Map<String, String> headers;
}

class PcPlayResolver {
  PcPlayResolver(this._api);
  final MobileApi _api;

  static const _ua =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:138.0) Gecko/20100101 Firefox/138.0';

  bool _isDirectMediaUrl(String url) {
    final lower = url.toLowerCase().split('?').first.split('#').first;
    const exts = [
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
    return exts.any(lower.endsWith);
  }

  bool _isPlayableHttpResponse(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 400) return false;
    final ct = (response.headers['content-type'] ?? '').toLowerCase();
    if (ct.contains('text/html')) return false;
    if (ct.contains('application/json')) return false;
    if (ct.contains('application/vnd.apple.mpegurl') ||
        ct.contains('application/x-mpegurl') ||
        ct.contains('video/') ||
        ct.contains('audio/') ||
        ct.contains('application/dash+xml') ||
        ct.contains('application/octet-stream') ||
        ct.contains('binary/octet-stream')) {
      return true;
    }
    // some servers return empty/unknown content-type for media; accept 2xx for direct media urls
    return ct.isEmpty;
  }

  Future<http.Response?> _probe(
    String candidate,
    Map<String, String> headers,
  ) async {
    final value = candidate.trim().replaceAll(' ', '%20');
    final lower = value.toLowerCase();
    if (lower.contains('player-code-') ||
        lower.startsWith('section:') ||
        lower.startsWith('cycani_section:')) {
      return null;
    }
    final uri = Uri.tryParse(value);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    try {
      return await http
          .get(
            uri,
            headers: {...headers, 'User-Agent': _ua, 'Range': 'bytes=0-0'},
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      return null;
    }
  }

  Future<String> _fetchFullBody(
    String candidate,
    Map<String, String> headers,
  ) async {
    final uri = Uri.tryParse(candidate.trim().replaceAll(' ', '%20'));
    if (uri == null) return '';
    try {
      final resp = await http
          .get(uri, headers: {...headers, 'User-Agent': _ua})
          .timeout(const Duration(seconds: 8));
      return resp.body;
    } catch (_) {
      return '';
    }
  }

  List<String> _extractEmbeddedMediaUrls(String body, String baseUrl) {
    if (body.isEmpty) return const [];
    final found = <String>[];
    final reg = RegExp(r'''https?:\/\/[^"'\\\s<>]+''', caseSensitive: false);
    for (final m in reg.allMatches(body)) {
      var u = m.group(0) ?? '';
      u = u.replaceAll('\\/', '/');
      if (_isDirectMediaUrl(u) || u.contains('.m3u8?') || u.contains('.mp4?')) {
        found.add(u);
      }
    }
    return found;
  }

  Future<String?> _tryCandidate(
    String candidate,
    Map<String, String> headers,
  ) async {
    if (_isDirectMediaUrl(candidate)) return candidate;
    final response = await _probe(candidate, headers);
    if (response == null) return null;
    if (_isPlayableHttpResponse(response)) return candidate;
    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    if (!contentType.contains('html') && !contentType.contains('json')) {
      return null;
    }
    final body = await _fetchFullBody(candidate, headers);
    for (final embedded in _extractEmbeddedMediaUrls(body, candidate)) {
      final embeddedResp = await _probe(embedded, headers);
      if (embeddedResp != null && _isPlayableHttpResponse(embeddedResp)) {
        return embedded;
      }
    }
    return null;
  }

  Future<PcResolvedPlay> resolve({
    required String rawUrl,
    required String playFromCode,
    required bool sourceNeedsParse,
    String? customParseUrl,
    String? referer,
  }) async {
    final normalized = rawUrl
        .trim()
        .replaceAll(r'\/', '/')
        .replaceAll(' ', '%20');
    final headers = <String, String>{
      'User-Agent': _ua,
      if ((referer ?? '').isNotEmpty) 'Referer': referer!.trim(),
    };

    if (_isDirectMediaUrl(normalized)) {
      return PcResolvedPlay(url: normalized, headers: headers);
    }

    String responseUrl(dynamic parsed) {
      if (parsed is String) return parsed.trim();
      if (parsed is! Map) return '';
      final data = parsed['data'];
      return (parsed['url'] ??
              parsed['play_url'] ??
              (data is Map ? (data['url'] ?? data['play_url']) : data) ??
              '')
          .toString()
          .trim();
    }

    Future<PcResolvedPlay?> checkResponse(dynamic parsed) async {
      final resolved = responseUrl(parsed);
      if (resolved.isEmpty) return null;
      final playable = await _tryCandidate(resolved, headers);
      if (playable == null) return null;
      return PcResolvedPlay(url: playable, headers: headers);
    }

    Future<PcResolvedPlay?> tryBackendParse() async {
      try {
        final parsed = await _api.getLegacy(
          '/v1/parse',
          queryParameters: {
            'url': normalized,
            if (playFromCode.trim().isNotEmpty) 'from': playFromCode.trim(),
          },
        );
        return await checkResponse(parsed);
      } catch (_) {
        return null;
      }
    }

    Future<PcResolvedPlay?> tryCustomParse() async {
      final endpoint = (customParseUrl ?? '').trim();
      if (endpoint.isEmpty) return null;
      try {
        final requestUrl = endpoint.contains('{url}')
            ? endpoint.replaceAll('{url}', Uri.encodeComponent(normalized))
            : endpoint + Uri.encodeComponent(normalized);
        final parsed = await _api.getLegacy(requestUrl);
        return await checkResponse(parsed);
      } catch (_) {
        return null;
      }
    }

    final uri = Uri.tryParse(normalized);
    final isHttp =
        uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
    if (sourceNeedsParse || !isHttp) {
      final byBackend = await tryBackendParse();
      if (byBackend != null) return byBackend;
      final byCustom = await tryCustomParse();
      if (byCustom != null) return byCustom;
      throw Exception('未解析到可播放媒体地址');
    }

    // 无需解析的 HTTP 地址只做可播探测和嵌入媒体提取。
    final playable = await _tryCandidate(normalized, headers);
    return PcResolvedPlay(url: playable ?? normalized, headers: headers);
  }
}

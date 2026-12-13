import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';

/// Whether [value] is a clean absolute HTTP(S) playback URL.
///
/// Reject malformed, relative, HTML/error, and otherwise dirty payloads before
/// handing anything to a native player. No particular media extension is
/// required because many CDNs use signed extensionless URLs.
bool isValidPlayUrl(String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return false;
  final lower = v.toLowerCase();
  if (!(lower.startsWith('http://') || lower.startsWith('https://'))) {
    return false;
  }
  if (v.contains('<') ||
      v.contains('>') ||
      v.contains('"') ||
      v.contains("'")) {
    return false;
  }
  if (v.runes.any((r) => r <= 0x20)) return false;
  // Uri.tryParse would silently rewrite malformed percent escapes to %25.
  if (RegExp(r'%(?![0-9A-Fa-f]{2})').hasMatch(v)) return false;
  final uri = Uri.tryParse(v);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

/// 通过后端云端解析播放地址（嗅探功能已删除：不做本地 WebView 嗅探）。
Future<String?> resolveWithSniff(
  BuildContext context, {
  required MobileApi api,
  required String rawUrl,
  String? customParseUrl,
  bool needsParse = false,
  String? from,
  String module = 'vod',
  int? mid,
}) async {
  final resolved = await api.resolvePlayDetailed(
    rawUrl,
    customParseUrl: customParseUrl,
    needsParse: needsParse,
    from: from,
    module: module,
    mid: mid,
  );
  // 嗅探功能已删除：只接受后端返回的可播放解析结果。
  if (isValidPlayUrl(resolved.url) && !resolved.sniff) return resolved.url;
  if (isValidPlayUrl(resolved.url)) return resolved.url;
  return null;
}

import 'package:share_plus/share_plus.dart';

import 'api/mobile_api.dart';

/// 生成并调起系统分享面板。
///
/// 分享链接优先使用站点根地址（去掉 `/api`），否则退回接口地址。
Future<void> shareVideo({
  required String title,
  String subtitle = '',
  int vodId = 0,
  String shareUrl = '',
}) async {
  final api = MobileApi.instance;
  final link = shareUrl.isNotEmpty ? shareUrl : _siteLink(api.baseUrl);
  final buffer = StringBuffer(title);
  if (subtitle.isNotEmpty) {
    buffer.write('\n$subtitle');
  }
  if (link.isNotEmpty) {
    buffer.write('\n$link');
    if (vodId > 0) buffer.write('/detail/$vodId');
  }
  await Share.share(
    buffer.toString(),
    subject: title,
  );
}

String _siteLink(String baseUrl) {
  final uri = Uri.tryParse(baseUrl);
  if (uri == null || uri.host.isEmpty) return baseUrl;
  return Uri(
    scheme: uri.scheme.isEmpty ? 'http' : uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
  ).toString();
}

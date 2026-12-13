import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/api/mobile_api.dart';

class SniffResult {
  const SniffResult({this.url = ''});
  final String url;
}

bool get sniffWebViewSupported =>
    Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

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

/// 通过后端云端解析播放地址（不在客户端本地 WebView 嗅探）。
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
  // 所有解析通过后端完成：本地不做 WebView 嗅探。
  if (!resolved.sniff && isValidPlayUrl(resolved.url)) return resolved.url;
  if (isValidPlayUrl(resolved.url) && !isValidPlayUrl(resolved.sniffUrl)) {
    return resolved.url;
  }
  return null;
}

class SniffWebViewPage extends StatefulWidget {
  const SniffWebViewPage({
    super.key,
    required this.sniffUrl,
    this.conditions = const <String, String>{},
    this.exclude = '',
    this.headers = const <String, String>{},
  });
  final String sniffUrl;
  final Map<String, String> conditions;
  final String exclude;
  final Map<String, String> headers;

  @override
  State<SniffWebViewPage> createState() => _SniffWebViewPageState();
}

class _SniffWebViewPageState extends State<SniffWebViewPage> {
  WebViewController? _controller;
  bool _done = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!sniffWebViewSupported || !isValidPlayUrl(widget.sniffUrl)) {
      Future.microtask(() {
        if (mounted) Navigator.of(context).pop(const SniffResult());
      });
      return;
    }
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            _check(req.url);
            return NavigationDecision.navigate;
          },
          onUrlChange: (change) {
            final u = change.url;
            if (u != null) _check(u);
          },
        ),
      );
    _controller = c;
    c.loadRequest(Uri.parse(widget.sniffUrl.trim()), headers: widget.headers);
    _timer = Timer(const Duration(seconds: 15), () {
      if (!mounted || _done) return;
      Navigator.of(context).pop(const SniffResult());
    });
  }

  bool _match(String url) {
    if (url.isEmpty) return false;
    final l = url.toLowerCase();
    if (widget.exclude.isNotEmpty && l.contains(widget.exclude.toLowerCase()))
      return false;
    if (widget.conditions.isEmpty) {
      return l.contains('.m3u8') ||
          l.contains('.mp4') ||
          l.contains('.flv') ||
          l.contains('.mpd');
    }
    for (final v in widget.conditions.values) {
      if (v.isNotEmpty && url.contains(v)) return true;
    }
    return false;
  }

  void _check(String url) {
    if (_done || !_match(url)) return;
    _done = true;
    _timer?.cancel();
    if (!mounted) return;
    Navigator.of(context).pop(SniffResult(url: url));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('嗅探中...')),
      body: _controller == null
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                Opacity(
                  opacity: 0.01,
                  child: WebViewWidget(controller: _controller!),
                ),
                const Center(child: CircularProgressIndicator()),
              ],
            ),
    );
  }
}

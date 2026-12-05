import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

class VersionManagePage extends StatefulWidget {
  const VersionManagePage({super.key});

  @override
  State<VersionManagePage> createState() => _VersionManagePageState();
}

class _VersionManagePageState extends State<VersionManagePage> {
  late Future<Map<String, dynamic>> _update;
  String _currentVersion = '';

  @override
  void initState() {
    super.initState();
    _update = _check();
  }

  Future<Map<String, dynamic>> _check() async {
    final info = await PackageInfo.fromPlatform();
    final currentVersion = '${info.version} (${info.buildNumber})';
    _currentVersion = currentVersion;
    return MobileApi.instance.checkUpdate(
      platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      version: info.version,
    );
  }

  void _reload() => setState(() {
    _currentVersion = '';
    _update = _check();
  });

  Future<void> _open(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Some platforms have no external handler for the supplied URL.
    }
    if (mounted) showGlassMessage(context, '无法打开更新链接');
  }

  @override
  Widget build(BuildContext context) => GlassScaffold(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: GlassIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            onTap: () => Navigator.of(context).maybePop(),
          ),
          title: const Text('版本管理'),
          trailing: IconButton(
            tooltip: '检查更新',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: _update,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const GlassLoading();
              }
              if (snapshot.hasError) {
                return GlassErrorView(
                  message: '检查更新失败：${snapshot.error}',
                  onRetry: _reload,
                );
              }
              final data = snapshot.data ?? const <String, dynamic>{};
              final version = asString(data['version']);
              final notes = asString(data['update_content']);
              final available = asBool(data['has_update']);
              final rawUrl = asString(data['update_url']);
              final parsedUrl = Uri.tryParse(rawUrl);
              final uri = parsedUrl != null && parsedUrl.hasScheme
                  ? parsedUrl
                  : Uri.tryParse(MobileApi.instance.resolveUrl(rawUrl));
              final validLink =
                  uri != null &&
                  (uri.scheme == 'https' || uri.scheme == 'http') &&
                  uri.host.isNotEmpty;
              return ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  ListTile(
                    title: const Text('当前版本'),
                    subtitle: Text(_currentVersion),
                  ),
                  ListTile(
                    title: Text(
                      version.isEmpty ? '后台尚未发布此平台的版本' : '后台发布版本：$version',
                    ),
                    subtitle: version.isEmpty
                        ? null
                        : Text(
                            available
                                ? (asBool(data['force_update'])
                                      ? '此版本要求更新'
                                      : '发现新版本')
                                : '当前版本无需更新',
                          ),
                  ),
                  if (notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: SelectableText(notes),
                    ),
                  if (available && validLink)
                    GradientButton(label: '打开更新链接', onTap: () => _open(uri)),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}

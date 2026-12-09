import 'package:idsfun/mobile/core/app_log.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'api/ssl_management.dart';

/// 统一分享面板：可分享到系统内 installed 的所有平台，并携带影视海报。
/// [posterUrl] 允许传服务端相对路径，内部会自动补全为绝对地址。
Future<void> showMediaShareSheet({
  required BuildContext context,
  required String title,
  required String posterUrl,
  required String shareUrl,
  VoidCallback? onShared,
}) async {
  final text = '$title\n$shareUrl\n来自 OVOfun';
  final api = OvoApiManager();

  Future<File?> preparePoster() async {
    if (posterUrl.trim().isEmpty) return null;
    try {
      final url = api.resolveServerUrl(posterUrl);
      final uri = Uri.tryParse(url);
      if (uri == null) return null;
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final dir = await getTemporaryDirectory();
      final ext = _posterExtension(url);
      final file = File(
        '${dir.path}/ovofun_share_${DateTime.now().millisecondsSinceEpoch}$ext',
      );
      await file.writeAsBytes(response.bodyBytes);
      return file;
    } catch (e) {
      appLog('准备分享海报失败: $e');
      return null;
    }
  }

  Future<void> shareTo(String platform) async {
    final poster = await preparePoster();
    final subject = '$platform分享：$title';
    try {
      if (poster != null) {
        final posterPath = poster.path.toLowerCase();
        final mimeType = posterPath.endsWith('.png')
            ? 'image/png'
            : posterPath.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg';
        await Share.shareXFiles(
          [XFile(poster.path, mimeType: mimeType)],
          text: text,
          subject: subject,
        );
      } else {
        await Share.share(text, subject: subject);
      }
      onShared?.call();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('分享失败: $e')));
      }
    }
  }

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      final platforms = <Map<String, dynamic>>[
        {'name': '微信', 'icon': Icons.chat_bubble_outline},
        {'name': '朋友圈', 'icon': Icons.photo_library_outlined},
        {'name': 'QQ', 'icon': Icons.forum_outlined},
        {'name': '微博', 'icon': Icons.public},
        {'name': '更多平台', 'icon': Icons.share},
      ];
      return Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.only(bottom: 24),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  '分享到',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    ...platforms.map((item) {
                      return _ShareOption(
                        icon: item['icon'] as IconData,
                        label: item['name'] as String,
                        onTap: () {
                          Navigator.pop(sheetContext);
                          shareTo(item['name'] as String);
                        },
                      );
                    }),
                    _ShareOption(
                      icon: Icons.copy,
                      label: '复制链接',
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: text));
                        Navigator.pop(sheetContext);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已复制分享链接')),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

String _posterExtension(String url) {
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
  if (path.endsWith('.png')) return '.png';
  if (path.endsWith('.webp')) return '.webp';
  return '.jpg';
}

class _ShareOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ShareOption({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              color: Color(0xFFF3F4F6),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.black87),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.black87),
          ),
        ],
      ),
    );
  }
}

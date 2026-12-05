import 'package:flutter/material.dart';

import '../reference/page/download_page.dart' as ref;

/// 兼容入口：统一使用 reference 下载管理页（与视频详情页下载使用同一 DownloadManager）。
class DownloadPage extends StatelessWidget {
  const DownloadPage({super.key});

  @override
  Widget build(BuildContext context) => const ref.DownloadPage();
}

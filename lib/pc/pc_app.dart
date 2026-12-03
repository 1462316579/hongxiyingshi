import 'package:flutter/material.dart';

import '../mobile/core/app_config.dart';
import 'pc_shell.dart';
import 'pc_theme.dart';
import 'vpn_detector.dart';

/// PC 端应用入口。
///
/// 桌面布局参考暗色流媒体平台：
/// 左侧固定侧边导航 + 顶部搜索/账户/窗口控制 + 主视觉区 + 卡片网格。
class PcApp extends StatelessWidget {
  const PcApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: PcTheme.dark,
      darkTheme: PcTheme.dark,
      themeMode: ThemeMode.dark,
      home: const PcShell(),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(
              minScaleFactor: 0.92,
              maxScaleFactor: 1.12,
            ),
          ),
          child: VpnGuard(child: child ?? const SizedBox.shrink()),
        );
      },
    );
  }
}

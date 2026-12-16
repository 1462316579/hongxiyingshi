import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'mobile/mobile_main.dart';
import 'pc/pc_app.dart';
import 'pc/pc_main.dart';

/// 应用入口。
///
/// 端侧拆分：
/// - Android / iOS → `lib/mobile`（Flutter 移动端，液态玻璃 UI）
/// - Windows / macOS / Linux → `lib/pc`（Flutter PC 端，桌面流媒体布局）
/// - Web → `lib/pc`（占位复用 PC 布局）
/// - Android TV → `lib/tv`（原生 Android 工程，不使用 Flutter）
///
/// TV 端不参与 Flutter 编译，因此这里只按移动端 / PC 端分流。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  if (kIsWeb) {
    runApp(const PcApp());
    return;
  }

  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
    case TargetPlatform.iOS:
      await runMobileApp();
      return;
    case TargetPlatform.windows:
    case TargetPlatform.macOS:
    case TargetPlatform.linux:
    case TargetPlatform.fuchsia:
      await runPcApp();
      return;
  }
}

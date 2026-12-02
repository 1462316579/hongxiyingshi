import 'dart:io';

import 'package:flutter/foundation.dart';

/// 桌面端统一判定。Windows / macOS / Linux 使用同一套 PC 样式与键鼠操作。
bool get isDesktopPlatform =>
    !kIsWeb &&
    (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

bool get isMobilePlatform =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

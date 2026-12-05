import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';
import 'core/session.dart';
import 'core/vpn_guard.dart';
import 'reference/models/ads_model.dart';
import 'reference/models/user_model.dart';

/// 移动端启动入口，由根目录 `lib/main.dart` 在 Android / iOS 上调用。
Future<void> runMobileApp() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Session.instance.init();
  } catch (e, st) {
    debugPrint('Session init failed: $e\n$st');
  }
  try {
    MediaKit.ensureInitialized();
  } catch (e, st) {
    debugPrint('MediaKit init failed: $e\n$st');
  }
  try {
    await UserStore().init();
  } catch (e, st) {
    debugPrint('UserStore init failed: $e\n$st');
  }
  unawaited(AdsManager.instance.init());

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF070B18),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  try {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  } catch (_) {}

  ErrorWidget.builder = (details) {
    return Material(
      color: const Color(0xFF070B18),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '启动异常: ${details.exception}',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ),
      ),
    );
  };

  runApp(const VpnGuard(child: MobileApp()));
}

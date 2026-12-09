import 'package:idsfun/mobile/core/app_log.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:permission_handler/permission_handler.dart';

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
    appLog('Session init failed: $e\n$st');
  }
  try {
    MediaKit.ensureInitialized();
  } catch (e, st) {
    appLog('MediaKit init failed: $e\n$st');
  }
  try {
    await UserStore().init();
  } catch (e, st) {
    appLog('UserStore init failed: $e\n$st');
  }
  unawaited(AdsManager.instance.init());
  await _requestStartupPermissions();

  final platformDark =
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
      Brightness.dark;
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: platformDark
          ? Brightness.light
          : Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: platformDark
          ? Brightness.light
          : Brightness.dark,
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

Future<void> _requestStartupPermissions() async {
  if (kIsWeb) return;
  if (defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS) {
    return;
  }
  final permissions = <Permission>[
    Permission.camera,
    Permission.photos,
    Permission.videos,
    Permission.audio,
    Permission.storage,
    Permission.notification,
    Permission.phone,
    Permission.locationWhenInUse,
  ];
  try {
    // 首次启动时统一申请常用权限；已授权/系统不支持的权限会被系统自动忽略。
    final statuses = await permissions.request();
    appLog('Startup permissions: $statuses');
  } catch (e) {
    appLog('Startup permission request failed: $e');
  }
}

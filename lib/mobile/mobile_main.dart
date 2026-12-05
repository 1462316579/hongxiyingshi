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

  await Session.instance.init();
  MediaKit.ensureInitialized();
  await UserStore().init();
  unawaited(AdsManager.instance.init());

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF070B18),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  runApp(const VpnGuard(child: MobileApp()));
}

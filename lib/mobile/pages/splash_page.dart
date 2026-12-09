import 'package:idsfun/mobile/core/app_log.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:yf_plugin/callback/ad_callback.dart';

import '../core/api/mobile_api.dart';
import '../reference/ads/ads_config.dart';
import '../reference/models/ads_model.dart';
import 'mobile_shell.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  static const Duration _minSplashDuration = Duration(seconds: 3);

  Map<String, bool>? _modules;
  Future<Map<String, bool>?>? _modulesFuture;
  bool _navigated = false;
  bool _showAd = false;
  Timer? _adTimeout;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _adTimeout?.cancel();
    super.dispose();
  }

  Future<void> _requestBasePermissions() async {
    try {
      final permissions = <Permission>[
        Permission.camera,
        Permission.notification,
      ];
      final statuses = await permissions.request();
      appLog('Base permissions: $statuses');
    } catch (_) {}
  }

  Future<void> _boot() async {
    final startedAt = DateTime.now();
    final permFuture = _requestBasePermissions();
    _modulesFuture = MobileApi.instance
        .fetchModuleConfig()
        .timeout(const Duration(seconds: 6))
        .then<Map<String, bool>?>((v) => v)
        .catchError((_) => null);

    // 广告初始化与模块配置并行，不强制等待启动图最小展示时长。
    try {
      await AdsManager.instance.init().timeout(const Duration(seconds: 6));
    } catch (_) {}

    if (!mounted || _navigated) return;

    final canShowYfSplash =
        AdsConfig.adSplashEnabled &&
        AdsConfig.yfEnabled &&
        AdsConfig.slot(AdsConfig.yfSplashId).isNotEmpty &&
        AdsManager.instance.yfInitialized;

    if (canShowYfSplash) {
      // 配置了开屏广告：直接显示广告覆盖层。
      setState(() => _showAd = true);
      _adTimeout = Timer(const Duration(seconds: 6), _goNext);
      unawaited(
        permFuture.timeout(const Duration(seconds: 8), onTimeout: () {}),
      );
      return;
    }

    // 无广告：展示启动图至少 3 秒后进入首页。
    try {
      _modules = await _modulesFuture;
    } catch (_) {
      _modules = null;
    }
    await permFuture.timeout(const Duration(seconds: 8), onTimeout: () {});
    final elapsed = DateTime.now().difference(startedAt);
    final remain = _minSplashDuration - elapsed;
    if (remain > Duration.zero) {
      await Future<void>.delayed(remain);
    }
    if (!mounted || _navigated) return;
    _goNext();
  }

  Future<void> _goNext() async {
    if (_navigated || !mounted) return;
    _navigated = true;
    _adTimeout?.cancel();
    if (_modules == null && _modulesFuture != null) {
      try {
        _modules = await _modulesFuture!.timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => MobileShell(initialModules: _modules),
        transitionDuration: const Duration(milliseconds: 250),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showAd) {
      final ad = AdsManager.instance.splashAdWidget(
        callBack: YFSplashCallBack(
          onClose: _goNext,
          onError: (code, message) {
            appLog('开屏广告错误: $code $message');
            _goNext();
          },
        ),
      );
      return Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/image/launch_image.jpg',
                fit: BoxFit.cover,
                alignment: Alignment.center,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: Colors.black),
              ),
              Positioned.fill(child: ad),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SizedBox.expand(
        child: Image.asset(
          'assets/image/launch_image.jpg',
          fit: BoxFit.cover,
          alignment: Alignment.center,
          errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black),
        ),
      ),
    );
  }
}

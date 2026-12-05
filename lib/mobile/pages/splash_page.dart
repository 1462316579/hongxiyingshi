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
  Map<String, bool>? _modules;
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
      debugPrint('Base permissions: $statuses');
    } catch (_) {}
  }

  Future<void> _boot() async {
    final minDelay = Future<void>.delayed(const Duration(seconds: 2));
    final permFuture = _requestBasePermissions();
    try {
      _modules = await MobileApi.instance.fetchModuleConfig().timeout(
        const Duration(seconds: 6),
      );
    } catch (_) {
      _modules = null;
    }
    await minDelay;
    await permFuture.timeout(const Duration(seconds: 8), onTimeout: () {});

    // Ensure ad config/sdk init attempted.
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
      setState(() => _showAd = true);
      _adTimeout = Timer(const Duration(seconds: 6), _goNext);
      return;
    }

    _goNext();
  }

  void _goNext() {
    if (_navigated || !mounted) return;
    _navigated = true;
    _adTimeout?.cancel();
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
            debugPrint('开屏广告错误: $code $message');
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

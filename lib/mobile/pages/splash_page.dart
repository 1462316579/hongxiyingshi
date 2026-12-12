import 'package:idsfun/mobile/core/app_log.dart';

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yf_plugin/callback/ad_callback.dart';

import '../core/api/mobile_api.dart';
import '../core/session.dart';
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

  Future<void> _boot() async {
    // Session 初始化（token 恢复）完成后再请求模块配置，
    // 否则 API 调用缺少 token，模块配置会失败导致底部导航缺失。
    try {
      await Session.initReady.timeout(const Duration(seconds: 6));
    } catch (_) {}

    _modulesFuture = MobileApi.instance
        .fetchModuleConfig()
        .timeout(const Duration(seconds: 6))
        .then<Map<String, bool>?>((v) => v)
        .catchError((_) => null);

    // 广告初始化与模块配置并行；启动图只来自后端自定义广告 position=6。
    try {
      await AdsManager.instance.init().timeout(const Duration(seconds: 6));
    } catch (_) {}

    if (!mounted || _navigated) return;

    final canShowYfSplash =
        AdsConfig.adSplashEnabled &&
        AdsConfig.yfEnabled &&
        AdsConfig.slot(AdsConfig.yfSplashId).isNotEmpty &&
        AdsManager.instance.yfInitialized;
    final canShowCustomSplash = _hasCustomSplashAds();

    if (canShowYfSplash || canShowCustomSplash) {
      // 配置了开屏广告：直接显示全屏广告覆盖层；无包内启动图。
      setState(() => _showAd = true);
      _adTimeout = Timer(const Duration(seconds: 6), _goNext);
      return;
    }

    try {
      _modules = await _modulesFuture;
    } catch (_) {
      _modules = null;
    }
    if (!mounted || _navigated) return;
    _goNext();
  }

  bool _hasCustomSplashAds() {
    final ads = AdsManager.instance;
    return ads.customAdvertsForPosition(6, dark: false).isNotEmpty ||
        ads.customAdvertsForPosition(6, dark: true).isNotEmpty;
  }

  Future<void> _openSplashAdvert(CustomAdvert ad) async {
    final link = ad.reqContent.trim();
    if (link.isEmpty) return;
    final uri = Uri.tryParse(link);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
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
        transitionDuration: const Duration(milliseconds: 220),
        transitionsBuilder: (_, animation, _, child) {
          // 过渡期间短暂黑底避免透明闪白；结束后恢复透明，
          // 否则黑底会一直留在路由子树，把 MobileShell 的背景/导航栏盖住。
          final bool fading = animation.value < 1.0;
          return ColoredBox(
            color: fading ? Colors.black : Colors.transparent,
            child: FadeTransition(opacity: animation, child: child),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showAd) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      final customAds = AdsManager.instance.customAdvertsForPosition(
        6,
        dark: dark,
      );

      // 后端 APP 管理 → 自定义广告 → 启动页广告（position=6）。
      if (customAds.isNotEmpty) {
        final ad = customAds.first;
        return Scaffold(
          backgroundColor: Colors.transparent,
          body: GestureDetector(
            onTap: () => _openSplashAdvert(ad),
            child: SizedBox.expand(
              child: CachedNetworkImage(
                imageUrl: MobileApi.instance.imageUrl(ad.content),
                fit: BoxFit.cover,
                alignment: Alignment.center,
                errorWidget: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        );
      }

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
        backgroundColor: Colors.transparent,
        body: SizedBox.expand(child: ad),
      );
    }

    return const Scaffold(
      backgroundColor: Colors.transparent,
      body: SizedBox.expand(),
    );
  }
}

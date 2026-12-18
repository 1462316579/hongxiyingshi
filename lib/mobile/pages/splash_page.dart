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
  bool _splashIsCustom = false;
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
    // 先快速拉取广告配置（开屏决策依赖它），避免长时间黑屏。
    try {
      await AdsManager.instance.loadConfig().timeout(
        const Duration(seconds: 2),
      );
    } catch (_) {}
    if (!AdsConfig.loaded) {
      try {
        await AdsManager.instance.loadConfig().timeout(
          const Duration(seconds: 2),
        );
      } catch (_) {}
    }

    if (!mounted || _navigated) return;

    final hasSdkSplashConfig =
        AdsConfig.adSplashEnabled &&
        ((AdsConfig.yfEnabled &&
                AdsConfig.slot(AdsConfig.yfSplashId).isNotEmpty) ||
            (AdsConfig.pangleEnabled &&
                AdsConfig.slot(AdsConfig.pangleSplashId).isNotEmpty) ||
            (AdsConfig.adMillEnabled &&
                AdsConfig.slot(AdsConfig.adMillSplashId).isNotEmpty));

    // 1) SDK 开屏广告（ad_splash_status + SDK splash_id）
    // 仅在 SDK 开屏已配置时才等待 SDK 初始化；否则不要阻塞启动。
    if (hasSdkSplashConfig) {
      try {
        await AdsManager.instance.init().timeout(const Duration(seconds: 4));
      } catch (_) {}

      if (!mounted || _navigated) return;

      final canShowYfSplash =
          AdsConfig.adSplashEnabled &&
          AdsConfig.yfEnabled &&
          AdsConfig.slot(AdsConfig.yfSplashId).isNotEmpty &&
          AdsManager.instance.yfInitialized;
      final canShowPangleSplash =
          AdsConfig.adSplashEnabled &&
          AdsConfig.pangleEnabled &&
          AdsConfig.slot(AdsConfig.pangleSplashId).isNotEmpty &&
          AdsManager.instance.pangleInitialized;
      final canShowAdMillSplash =
          AdsConfig.adSplashEnabled &&
          AdsConfig.adMillEnabled &&
          AdsConfig.slot(AdsConfig.adMillSplashId).isNotEmpty &&
          (AdsManager.instance.adMillInitialized ||
              AdsManager.instance.huijingInitialized);

      if (canShowYfSplash || canShowPangleSplash || canShowAdMillSplash) {
        appLog(
          'Splash 显示SDK开屏: yf=$canShowYfSplash(${AdsConfig.yfSplashId}) '
          'pangle=$canShowPangleSplash(${AdsConfig.pangleSplashId}) '
          'adMill=$canShowAdMillSplash(${AdsConfig.adMillSplashId}) '
          'adSplashEnabled=${AdsConfig.adSplashEnabled}',
        );
        setState(() {
          _showAd = true;
          _splashIsCustom = false;
        });
        _adTimeout = Timer(const Duration(seconds: 15), _goNext);
        return;
      }
      // SDK 已配置但初始化/展示条件未满足：按“SDK 优先”原则不抢先显示自定义图，
      // 继续走下面的自定义兜底/直接进入首页。
      appLog(
        'Splash SDK已配置但不可展示: '
        'yfEnabled=${AdsConfig.yfEnabled} yfInit=${AdsManager.instance.yfInitialized} yfSplashId=${AdsConfig.yfSplashId} '
        'pangleEnabled=${AdsConfig.pangleEnabled} pangleInit=${AdsManager.instance.pangleInitialized} pangleSplashId=${AdsConfig.pangleSplashId} '
        'adMillEnabled=${AdsConfig.adMillEnabled} adMillInit=${AdsManager.instance.adMillInitialized} adMillSplashId=${AdsConfig.adMillSplashId}',
      );
    } else {
      // 没有 SDK 开屏配置时，后台初始化 SDK（不阻塞自定义启动图/首页）
      unawaited(AdsManager.instance.init());
    }

    // 2) 自定义启动页广告（position=6），独立于 SDK 开屏
    if (_hasCustomSplashAds()) {
      appLog('Splash 显示自定义启动页广告(position=6)');
      setState(() {
        _showAd = true;
        _splashIsCustom = true;
      });
      _adTimeout = Timer(const Duration(seconds: 6), _goNext);
      return;
    }

    appLog(
      'Splash 跳过: adSplashEnabled=${AdsConfig.adSplashEnabled} '
      'yfEnabled=${AdsConfig.yfEnabled} yfInit=${AdsManager.instance.yfInitialized} yfSplashId=${AdsConfig.yfSplashId} '
      'pangleEnabled=${AdsConfig.pangleEnabled} pangleInit=${AdsManager.instance.pangleInitialized} pangleSplashId=${AdsConfig.pangleSplashId} '
      'adMillEnabled=${AdsConfig.adMillEnabled} adMillInit=${AdsManager.instance.adMillInitialized} adMillSplashId=${AdsConfig.adMillSplashId} '
      'customSplash=${_hasCustomSplashAds()}',
    );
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
          // 过渡期间保持不透明底色，避免首页/导航栏在广告结束瞬间透出。
          if (animation.status != AnimationStatus.completed) {
            final dark =
                WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                Brightness.dark;
            return ColoredBox(
              color: dark ? const Color(0xFF14122B) : const Color(0xFFF6F7FB),
            );
          }
          return child;
        },
      ),
    );
  }

  Widget _buildCustomSplash() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final adsMgr = AdsManager.instance;
    var customAds = adsMgr.customAdvertsForPosition(6, dark: dark);
    // 兼容后台只配置了单一主题的启动页广告
    if (customAds.isEmpty)
      customAds = adsMgr.customAdvertsForPosition(6, dark: !dark);
    if (customAds.isEmpty) {
      customAds = <CustomAdvert>[
        ...adsMgr.customAdvertsForPosition(6, dark: false),
        ...adsMgr.customAdvertsForPosition(6, dark: true),
      ];
    }

    if (customAds.isNotEmpty) {
      final ad = customAds.first;
      final imgUrl = MobileApi.instance.imageUrl(ad.content);
      if (imgUrl.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _goNext());
        return const Scaffold(
          backgroundColor: Colors.black,
          body: SizedBox.shrink(),
        );
      }
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTap: () => _openSplashAdvert(ad),
              child: SizedBox.expand(
                child: CachedNetworkImage(
                  imageUrl: imgUrl,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  errorWidget: (_, _, _) {
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => _goNext(),
                    );
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ),
            Positioned(
              top: MediaQuery.of(context).padding.top + 12,
              right: 16,
              child: GestureDetector(
                onTap: _goNext,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text(
                    '跳过',
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _goNext());
    return const Scaffold(
      backgroundColor: Colors.black,
      body: SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showAd) {
      // 自定义启动页广告（position=6）- 独立于 SDK 开屏
      if (_splashIsCustom) {
        return _buildCustomSplash();
      }

      // SDK 开屏广告：SDK 渲染失败/空组件时回退到自定义启动图（若有），
      // 避免黑屏 6 秒后直接进首页。
      final ad = AdsManager.instance.splashAdWidget(
        callBack: YFSplashCallBack(
          onClose: _goNext,
          onError: (code, message) {
            appLog('开屏广告错误: $code $message');
            if (_hasCustomSplashAds()) {
              _adTimeout?.cancel();
              _adTimeout = Timer(const Duration(seconds: 8), _goNext);
              if (mounted) {
                setState(() {
                  _splashIsCustom = true;
                });
              }
              return;
            }
            _goNext();
          },
        ),
      );
      final isEmptyAd =
          ad is SizedBox &&
          (ad.width == 0.0 && ad.height == 0.0) &&
          ad.child == null;
      if (isEmptyAd) {
        if (_hasCustomSplashAds()) {
          return _buildCustomSplash();
        }
        WidgetsBinding.instance.addPostFrameCallback((_) => _goNext());
        return const Scaffold(
          backgroundColor: Colors.black,
          body: SizedBox.shrink(),
        );
      }
      return Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.expand(child: ad),
      );
    }

    // 等待广告配置/初始化期间保持不透明底色（避免透明窗口影响开屏广告），
    // 颜色与原生 launch 背景一致，避免进入软件先白屏/黑屏闪烁。
    final dark =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
        Brightness.dark;
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF14122B) : const Color(0xFFF6F7FB),
      body: const SizedBox.expand(),
    );
  }
}

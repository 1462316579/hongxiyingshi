import 'dart:async';

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:idsfun/mobile/reference/models/banner_model.dart';
import 'package:idsfun/mobile/widgets/app_image_fallback.dart';

class BannerWidget extends StatefulWidget {
  final List<BannerModel> banners;
  final double height;
  final Function(int)? onBannerTap;

  /// SDK / ad pages rendered inside the same carousel slot as image banners.
  /// These are not separate blocks below the carousel.
  final List<Widget> adWidgets;
  final bool autoScroll;
  final Duration autoScrollInterval;

  const BannerWidget({
    super.key,
    required this.banners,
    this.height = 200,
    this.onBannerTap,
    this.adWidgets = const <Widget>[],
    this.autoScroll = true,
    this.autoScrollInterval = const Duration(seconds: 4),
  });

  @override
  State<BannerWidget> createState() => _BannerWidgetState();
}

class _BannerWidgetState extends State<BannerWidget> {
  late final PageController _pageController = PageController(viewportFraction: 0.88);
  Timer? _autoScrollTimer;
  int _autoScrollRun = 0;
  double _currentPage = 0;

  int get _itemCount => widget.banners.length + widget.adWidgets.length;

  @override
  void initState() {
    super.initState();
    _pageController.addListener(() {
      if (!mounted || _pageController.page == null) return;
      setState(() {
        _currentPage = _pageController.page!;
      });
    });
    _restartAutoScroll();
  }

  @override
  void didUpdateWidget(covariant BannerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldCount = oldWidget.banners.length + oldWidget.adWidgets.length;
    if (oldCount != _itemCount ||
        oldWidget.autoScroll != widget.autoScroll ||
        oldWidget.autoScrollInterval != widget.autoScrollInterval) {
      _restartAutoScroll();
    }
    if (_currentPage.round() >= _itemCount &&
        _pageController.hasClients &&
        _itemCount > 0) {
      _pageController.jumpToPage(0);
    }
  }

  void _restartAutoScroll() {
    final run = ++_autoScrollRun;
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    _scheduleAutoScroll(run);
  }

  void _scheduleAutoScroll(int run) {
    if (run != _autoScrollRun) return;
    if (!widget.autoScroll || _itemCount < 2) return;
    if (widget.autoScrollInterval <= Duration.zero) return;

    _autoScrollTimer = Timer(widget.autoScrollInterval, () async {
      _autoScrollTimer = null;
      if (run != _autoScrollRun) return;
      if (!mounted || !_pageController.hasClients || _itemCount < 2) return;
      final currentPage = _pageController.page?.round() ?? _currentPage.round();
      final nextPage = (currentPage + 1) % _itemCount;
      try {
        await _pageController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      } catch (_) {
        // A scroll position can disappear during route/layout transitions.
      }
      if (run != _autoScrollRun || !mounted) return;
      _scheduleAutoScroll(run);
    });
  }

  @override
  void dispose() {
    _autoScrollRun++;
    _autoScrollTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_itemCount == 0) return const SizedBox.shrink();

    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: _itemCount,
            itemBuilder: (context, index) {
              final delta = (index - _currentPage).abs().clamp(0.0, 1.0);
              final scale = 1.0 - (delta * 0.06);
              final opacity = 1.0 - (delta * 0.15);

              Widget content;
              VoidCallback? onTap;
              String? title;
              bool isAd = false;

              if (index >= widget.banners.length) {
                isAd = true;
                content = Container(
                  color: const Color(0xFFF2F3F5),
                  alignment: Alignment.center,
                  child: widget.adWidgets[index - widget.banners.length],
                );
              } else {
                final banner = widget.banners[index];
                final String imageUrl = Uri.decodeFull(
                  banner.imageUrl.replaceAll(r'\/', '/'),
                );
                title = banner.vodName;
                onTap = widget.onBannerTap == null
                    ? null
                    : () => widget.onBannerTap!(banner.vodId);
                content = CachedNetworkImage(
                  imageUrl: imageUrl,
                  memCacheWidth: 600,
                  memCacheHeight: 900,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  placeholder: (context, url) =>
                      const AppImageFallback(loading: true),
                  errorWidget: (context, url, error) =>
                      const AppImageFallback(),
                );
              }

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Transform.scale(
                  scale: scale,
                  child: Opacity(
                    opacity: opacity,
                    child: GestureDetector(
                      onTap: onTap,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            content,
                            // 底部渐变遮罩
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    stops: const [0.55, 1.0],
                                    colors: [
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.68),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (isAd)
                              Positioned(
                                left: 12,
                                top: 12,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.35),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    '广告',
                                    style: TextStyle(color: Colors.white, fontSize: 10),
                                  ),
                                ),
                              ),
                            if (title != null && title.trim().isNotEmpty)
                              Positioned(
                                left: 14,
                                right: 64,
                                bottom: 12,
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    height: 1.2,
                                    shadows: [Shadow(color: Colors.black38, blurRadius: 4)],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            right: 24,
            bottom: 14,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(_itemCount, (index) {
                final active = index == _currentPage.round();
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(left: 4),
                  width: active ? 14 : 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: active ? Colors.white : Colors.white.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 2)],
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

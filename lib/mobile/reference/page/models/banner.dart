import 'dart:async';

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:idsfun/mobile/reference/models/banner_model.dart';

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
  final PageController _pageController = PageController();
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
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: PageView.builder(
              controller: _pageController,
              itemCount: _itemCount,
              itemBuilder: (context, index) {
                if (index >= widget.banners.length) {
                  // SDK carousel ads occupy real pages in the same PageView;
                  // no separate ad strip is rendered outside the carousel.
                  return Container(
                    color: Colors.transparent,
                    alignment: Alignment.center,
                    child: widget.adWidgets[index - widget.banners.length],
                  );
                }

                final banner = widget.banners[index];
                final String imageUrl = Uri.decodeFull(
                  banner.imageUrl.replaceAll(r'\/', '/'),
                );

                return GestureDetector(
                  onTap: () {
                    if (widget.onBannerTap != null) {
                      widget.onBannerTap!(banner.vodId);
                    }
                  },
                  child: Stack(
                    children: [
                      CachedNetworkImage(
                        imageUrl: imageUrl,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                        placeholder: (context, url) => Container(
                          color: Colors.grey[200],
                          child: const Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 2.0,
                              color: Color(0xFF00B0F0),
                            ),
                          ),
                        ),
                        errorWidget: (context, url, error) => Container(
                          color: Colors.grey[200],
                          child: Center(
                            child: Icon(Icons.error, color: Colors.grey[400]),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 16,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.7),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.8],
                            ),
                          ),
                          child: Text(
                            banner.vodName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Positioned(
            bottom: 16,
            right: 16,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(_itemCount, (index) {
                return Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: index == _currentPage.round()
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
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

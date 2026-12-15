part of 'vedios.dart';

extension _VideoDetailPageContent on _VideoDetailPageState {
  Widget _buildContent() {
    final bool showInitialLoading = false; // 进入详情页不阻塞加载
    return Column(
      children: [
        _buildDanmakuTabBar(),
        Expanded(
          child: showInitialLoading
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                )
              : PageView(
                  controller: _pageController,
                  onPageChanged: (index) {
                    setState(() {
                      _currentTab = index == 0
                          ? '简介'
                          : (index == 1 ? '评论' : '影评');
                      _tabIndicatorPosition = index.toDouble();
                      _builtTabs.add(index);
                      if (_currentTab == '评论' &&
                          _commentList.isEmpty &&
                          !_isLoadingComments) {
                        _fetchComments();
                      }
                      if (_currentTab == '影评') {
                        _fetchScoreDetails();
                        _fetchScoreReviews();
                      }
                    });
                  },
                  children: [
                    NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (!_showRecommendations &&
                            n.metrics.maxScrollExtent > 0 &&
                            n.metrics.pixels >=
                                n.metrics.maxScrollExtent - 300) {
                          setState(() => _showRecommendations = true);
                        }
                        return false;
                      },
                      child: SingleChildScrollView(
                        controller: _mainScrollController,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AdsManager.instance.bannerAdWidget(
                              enabled: AdsConfig.adDetailBannerEnabled,
                            ), // 播放器下面SDK广告位
                            _buildVideoInfo(),
                            if (_showRecommendations)
                              _buildRelatedVideos()
                            else
                              const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                    _builtTabs.contains(1)
                        ? Column(
                            children: [
                              CustomAdWidget(
                                position: 5,
                                height: 80,
                                margin: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                              ),
                              AdsManager.instance.bannerAdWidget(
                                enabled: AdsConfig.adDetailBannerEnabled,
                              ),
                              Expanded(child: _buildComments()),
                            ],
                          )
                        : const SizedBox.shrink(),
                    _builtTabs.contains(2)
                        ? Column(
                            children: [
                              AdsManager.instance.bannerAdWidget(
                                enabled: AdsConfig.adDetailBannerEnabled,
                              ),
                              Expanded(child: _buildReviews()),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ],
                ),
        ),
      ],
    );
  }

  // 构建视频信息区域（简介）
  Widget _buildVideoInfo() {
    if (_videoDetail == null) {
      return const SizedBox.shrink();
    }

    final scheme = Theme.of(context).colorScheme;
    final textMain = scheme.onSurface;
    final textSub = scheme.onSurfaceVariant;
    final cardBg = scheme.surface;

    final String title = (_videoDetail!['vod_name'] ?? '').toString();
    final String remarks = (_videoDetail!['vod_remarks'] ?? '').toString();
    final String year = (_videoDetail!['vod_year'] ?? '').toString();
    final String area = (_videoDetail!['vod_area'] ?? '').toString();
    final String lang = (_videoDetail!['vod_lang'] ?? '').toString();
    final String director = (_videoDetail!['vod_director'] ?? '').toString();
    final String actor = (_videoDetail!['vod_actor'] ?? '').toString();
    final String content = (_videoDetail!['vod_content'] ?? '').toString();
    final String pic = MobileApi.instance.imageUrl((_videoDetail?['vod_pic'] ?? '').toString());

    String type = '';
    final dynamic typeRaw = _videoDetail?['type_name'] ?? _videoDetail?['vod_type_name'] ?? _videoDetail?['typeName'] ?? _videoDetail?['vod_class'];
    if (typeRaw != null && typeRaw.toString().trim().isNotEmpty) {
      type = typeRaw.toString().trim();
    } else {
      final dynamic t = _videoDetail?['type'];
      if (t is Map) {
        type = (t['type_name'] ?? t['name'] ?? '').toString().trim();
      } else if (t != null && t.toString().trim().isNotEmpty && int.tryParse(t.toString().trim()) == null) {
        type = t.toString().trim();
      }
    }

    final cleanContent = content
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .trim();

    Widget metaLine(String label, String value) {
      if (value.trim().isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 52,
              child: Text(label, style: TextStyle(fontSize: 13, color: textSub)),
            ),
            Expanded(
              child: Text(value, style: TextStyle(fontSize: 13, color: textMain, height: 1.5)),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 110,
                    height: 154,
                    child: pic.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: pic,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Container(color: Colors.black12),
                          )
                        : Container(color: Colors.black12),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isNotEmpty ? title : '未命名影片',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: textMain, height: 1.3),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (remarks.isNotEmpty) _introTag(remarks),
                          if (year.isNotEmpty) _introTag(year),
                          if (area.isNotEmpty) _introTag(area),
                          if (lang.isNotEmpty) _introTag(lang),
                          if (type.isNotEmpty) _introTag(type),
                        ],
                      ),
                      metaLine('导演', director),
                      metaLine('主演', actor),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 3)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('播放源', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textMain)),
                    const Spacer(),
                    Text('共${_currentPlayFromIndex < _playUrlsList.length ? _playUrlsList[_currentPlayFromIndex].length : 0}集',
                        style: TextStyle(fontSize: 12, color: textSub)),
                  ],
                ),
                const SizedBox(height: 12),
                if (_playFromList.isEmpty)
                  Text('暂无播放源', style: TextStyle(fontSize: 13, color: textSub))
                else
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _playFromList.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, idx) {
                        final selected = idx == _currentPlayFromIndex;
                        return GestureDetector(
                          onTap: () { if (!selected) _switchPlayFrom(idx); },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected ? const Color(0xFFEAF7F1) : const Color(0xFFF3F5F8),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: selected ? const Color(0xFF2FA36B) : Colors.transparent),
                            ),
                            child: Text(
                              _playFromList[idx],
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                                color: selected ? const Color(0xFF2FA36B) : textMain,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 14),
                if (_currentPlayFromIndex < _playUrlsList.length && _playUrlsList[_currentPlayFromIndex].isNotEmpty)
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: List.generate(_playUrlsList[_currentPlayFromIndex].length, (i) {
                      final ep = _playUrlsList[_currentPlayFromIndex][i];
                      final selected = i == _currentEpisodeIndex;
                      final name = (ep['name'] ?? '第${i + 1}集').toString();
                      return GestureDetector(
                        onTap: () => _switchEpisode(i),
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 72),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: selected ? const Color(0xFFEAF7F1) : const Color(0xFFF7F8FA),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: selected ? const Color(0xFF2FA36B) : const Color(0xFFE9EBEF)),
                          ),
                          child: Text(
                            name,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: selected ? const Color(0xFF2FA36B) : textMain,
                              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                        ),
                      );
                    }),
                  )
                else
                  Text('暂无选集', style: TextStyle(fontSize: 13, color: textSub)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 3)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('简介', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textMain))),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => VideoBlurbDetailPage(
                              title: title,
                              blurb: cleanContent.isNotEmpty ? cleanContent : '暂无简介',
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                        child: Text('更多', style: TextStyle(fontSize: 13, color: textSub)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => VideoBlurbDetailPage(
                          title: title,
                          blurb: cleanContent.isNotEmpty ? cleanContent : '暂无简介',
                        ),
                      ),
                    );
                  },
                  child: Text(
                    cleanContent.isNotEmpty ? cleanContent : '暂无简介',
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, height: 1.75, color: textSub),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _introTag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F5F8),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12, color: Color(0xFF555555))),
    );
  }
}

class _SourceSwitchIcon extends StatelessWidget {
  const _SourceSwitchIcon({this.size = 22, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _SourceSwitchPainter(color)),
    );
  }
}

class _SourceSwitchPainter extends CustomPainter {
  const _SourceSwitchPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.075
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final s = size.width;
    final r = Radius.circular(s * 0.12);
    final gap = s * 0.16;

    // Top-left large L-shaped hollow block (big rounded rect missing bottom-right inner corner)
    final big = s * 0.58;
    final tl = Path()
      ..moveTo(gap + big * 0.35, gap)
      ..lineTo(gap + big - r.x, gap)
      ..arcToPoint(Offset(gap + big, gap + r.y), radius: r)
      ..lineTo(gap + big, gap + big * 0.45)
      ..lineTo(gap + big * 0.62, gap + big * 0.45)
      ..lineTo(gap + big * 0.62, gap + big)
      ..lineTo(gap + r.x, gap + big)
      ..arcToPoint(Offset(gap, gap + big - r.y), radius: r)
      ..lineTo(gap, gap + r.y)
      ..arcToPoint(Offset(gap + r.x, gap), radius: r)
      ..close();
    canvas.drawPath(tl, p);

    // Bottom-right inverted L-shaped hollow block (symmetric)
    final br = Path()
      ..moveTo(s - gap - big * 0.35, s - gap)
      ..lineTo(s - gap - big + r.x, s - gap)
      ..arcToPoint(Offset(s - gap - big, s - gap - r.y), radius: r)
      ..lineTo(s - gap - big, s - gap - big * 0.45)
      ..lineTo(s - gap - big * 0.62, s - gap - big * 0.45)
      ..lineTo(s - gap - big * 0.62, s - gap - big)
      ..lineTo(s - gap - r.x, s - gap - big)
      ..arcToPoint(Offset(s - gap, s - gap - big + r.y), radius: r)
      ..lineTo(s - gap, s - gap - r.y)
      ..arcToPoint(Offset(s - gap - r.x, s - gap), radius: r)
      ..close();
    canvas.drawPath(br, p);

    // Top-right small hollow rounded rect
    final smallW = s * 0.28;
    final smallH = s * 0.22;
    final tr = RRect.fromRectAndRadius(
      Rect.fromLTWH(s - gap - smallW, gap, smallW, smallH),
      r,
    );
    canvas.drawRRect(tr, p);

    // Bottom-left small hollow rounded rect
    final bl = RRect.fromRectAndRadius(
      Rect.fromLTWH(gap, s - gap - smallH, smallW, smallH),
      r,
    );
    canvas.drawRRect(bl, p);
  }

  @override
  bool shouldRepaint(covariant _SourceSwitchPainter oldDelegate) =>
      oldDelegate.color != color;
}

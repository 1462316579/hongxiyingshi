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
    final d = _videoDetail;
    if (d == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final textMain = scheme.onSurface;
    final textSub = scheme.onSurfaceVariant;
    final cardBg = scheme.surface;

    String s(dynamic v) => (v ?? '').toString().trim();
    final title = s(d['vod_name']);
    final remarks = s(d['vod_remarks']);
    final year = s(d['vod_year']);
    final area = s(d['vod_area']);
    final lang = s(d['vod_lang']);
    final type = s(d['type_name']).isNotEmpty ? s(d['type_name']) : s(d['vod_class']);
    final director = s(d['vod_director']);
    final actor = s(d['vod_actor']);
    final content = s(d['vod_content'])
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
    final pic = MobileApi.instance.imageUrl(s(d['vod_pic']));

    final tags = <String>[remarks, year, area, lang, type].where((e) => e.isNotEmpty).toList();

    Widget infoRow(String label, String value) {
      if (value.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 56, child: Text(label, style: TextStyle(fontSize: 13, color: textSub))),
            Expanded(child: Text(value, style: TextStyle(fontSize: 14, color: textMain, height: 1.6))),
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
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 112,
                    height: 156,
                    child: pic.isNotEmpty
                        ? CachedNetworkImage(imageUrl: pic, fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(color: Colors.black12))
                        : Container(color: Colors.black12, child: Icon(Icons.movie_outlined, color: textSub)),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title.isEmpty ? '未命名' : title,
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: textMain, height: 1.3)),
                      if (tags.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: tags.map((t) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: const Color(0xFFF3F5F8), borderRadius: BorderRadius.circular(999)),
                            child: Text(t, style: const TextStyle(fontSize: 12, color: Color(0xFF666666))),
                          )).toList(),
                        ),
                      ],
                      infoRow('导演', director),
                      infoRow('主演', actor),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            decoration: BoxDecoration(color: cardBg.withValues(alpha: 0.96), borderRadius: BorderRadius.circular(16)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _staticAction(icon: Icons.play_circle_outline, label: '播放'),
                _staticAction(icon: Icons.swap_horiz_rounded, label: '换源'),
                _staticAction(icon: Icons.favorite_border_rounded, label: '收藏'),
                _staticAction(icon: Icons.share_outlined, label: '分享'),
                _staticAction(icon: Icons.download_outlined, label: '下载'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: cardBg.withValues(alpha: 0.96), borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('播放源', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textMain)),
                const SizedBox(height: 10),
                Text('暂无播放源', style: TextStyle(fontSize: 13, color: textSub)),
                const SizedBox(height: 12),
                Text('选集', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textMain)),
                const SizedBox(height: 10),
                Text('暂无选集', style: TextStyle(fontSize: 13, color: textSub)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: cardBg.withValues(alpha: 0.96), borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('简介', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textMain)),
                const SizedBox(height: 10),
                Text(content.isEmpty ? '暂无简介' : content, style: TextStyle(fontSize: 14, color: textSub, height: 1.8)),
              ],
            ),
          ),
        ],
      ),
    );
  }
  Widget _staticAction({required IconData icon, required String label}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 24, color: const Color(0xFF444444)),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF666666))),
      ],
    );
  }
}


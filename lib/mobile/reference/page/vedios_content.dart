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

    const accent = Color(0xFF2FA36B);
    const accentSoft = Color(0xFFEAF7F1);
    final scheme = Theme.of(context).colorScheme;
    final cardBg = scheme.surface;
    final textMain = scheme.onSurface;
    final textSub = scheme.onSurfaceVariant;

    String sv(dynamic v) => (v ?? '').toString().trim();
    final title = sv(d['vod_name']);
    final remarks = sv(d['vod_remarks']);
    final year = sv(d['vod_year']);
    final area = sv(d['vod_area']);
    final lang = sv(d['vod_lang']);
    final director = sv(d['vod_director']);
    final actor = sv(d['vod_actor']);
    final type = sv(d['type_name']).isNotEmpty ? sv(d['type_name']) : sv(d['vod_class']);
    final content = sv(d['vod_content'])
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
    final pic = MobileApi.instance.imageUrl(sv(d['vod_pic']));
    final tags = <String>[remarks, year, area, lang, type].where((e) => e.isNotEmpty).toList();
    final episodesCount = _currentPlayFromIndex < _playUrlsList.length ? _playUrlsList[_currentPlayFromIndex].length : 0;

    Widget tag(String t) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: accentSoft, borderRadius: BorderRadius.circular(999)),
      child: Text(t, style: const TextStyle(fontSize: 11, color: accent, fontWeight: FontWeight.w500)),
    );

    Widget meta(String label, String value) {
      if (value.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 52, child: Text(label, style: TextStyle(fontSize: 13, color: textSub))),
          Expanded(child: Text(value, style: TextStyle(fontSize: 13, color: textMain, height: 1.5))),
        ]),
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
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 3))],
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(width: 110, height: 154,
                  child: pic.isNotEmpty
                    ? CachedNetworkImage(imageUrl: pic, fit: BoxFit.cover, errorWidget: (_, __, ___) => Container(color: Colors.black12))
                    : Container(color: Colors.black12)),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title.isEmpty ? '未命名影片' : title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: textMain, height: 1.3)),
                const SizedBox(height: 10),
                if (tags.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: tags.map(tag).toList()),
                meta('导演', director),
                meta('主演', actor),
              ])),
            ]),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            decoration: BoxDecoration(
              color: cardBg.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 3))],
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _staticAction(icon: Icons.play_circle_outline, label: '播放', onTap: _startPlayback),
              _staticAction(icon: Icons.swap_horiz_rounded, label: '换源', onTap: () {
                if (_playFromList.isEmpty) return;
                final next = (_currentPlayFromIndex + 1) % _playFromList.length;
                _switchPlayFrom(next);
              }),
              _staticAction(icon: Icons.favorite_border_rounded, label: '收藏', onTap: null),
              _staticAction(icon: Icons.share_outlined, label: '分享', onTap: () => _shareVideo()),
              _staticAction(icon: Icons.download_outlined, label: '下载', onTap: _showDownloadSheet),
            ]),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 3))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 22, height: 22, decoration: BoxDecoration(color: accentSoft, borderRadius: BorderRadius.circular(6)),
                  child: const Icon(AppIcons.playCircle, size: 16, color: accent)),
                const SizedBox(width: 8),
                Text('播放源', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textMain)),
                const Spacer(),
                Text('共$episodesCount集', style: TextStyle(fontSize: 12, color: textSub)),
              ]),
              const SizedBox(height: 12),
              if (_playFromList.isEmpty)
                Text('暂无播放源', style: TextStyle(fontSize: 13, color: textSub))
              else
                SizedBox(height: 40, child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _playFromList.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) {
                    final selected = idx == _currentPlayFromIndex;
                    return GestureDetector(
                      onTap: () { if (!selected) _switchPlayFrom(idx); },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected ? accentSoft : const Color(0xFFF3F5F8),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: selected ? accent : Colors.transparent),
                        ),
                        child: Text(_playFromList[idx], style: TextStyle(fontSize: 13, fontWeight: selected ? FontWeight.w600 : FontWeight.w500, color: selected ? accent : textMain)),
                      ),
                    );
                  },
                )),
              const SizedBox(height: 12),
              if (episodesCount == 0)
                Text('暂无选集', style: TextStyle(fontSize: 13, color: textSub))
              else
                SizedBox(height: 44, child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: episodesCount,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) {
                    final selected = idx == _currentEpisodeIndex;
                    final ep = _playUrlsList[_currentPlayFromIndex][idx];
                    final name = (ep['name'] ?? '第${idx + 1}集').toString();
                    return GestureDetector(
                      onTap: () { if (!selected) _switchEpisode(idx); },
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 84),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: selected ? accentSoft : const Color(0xFFF7F8FA),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: selected ? accent : const Color(0xFFE9EBEF)),
                        ),
                        child: Text(name, style: TextStyle(fontSize: 13, color: selected ? accent : textMain, fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
                      ),
                    );
                  },
                )),
            ]),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 3))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('简介', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textMain)),
              const SizedBox(height: 10),
              Text(content.isEmpty ? '暂无简介' : content, style: TextStyle(fontSize: 14, color: textSub, height: 1.8)),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _staticAction({required IconData icon, required String label, VoidCallback? onTap}) {
    final child = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 24, color: const Color(0xFF444444)),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF666666))),
      ],
    );
    if (onTap == null) return Opacity(opacity: 0.45, child: child);
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: child);
  }
}


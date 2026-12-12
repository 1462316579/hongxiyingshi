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
                          ? '详情'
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

  // 构建视频信息区域
  Widget _buildVideoInfo() {
    if (_videoDetail == null) {
      return const SizedBox.shrink();
    }

    const accent = Color(0xFF2FA36B);
    const accentSoft = Color(0xFFEAF7F1);
    final scheme = Theme.of(context).colorScheme;
    final cardBg = scheme.surface;
    final textMain = scheme.onSurface;
    final textSub = scheme.onSurfaceVariant;

    // 后端返回的数值字段（vod_up、vod_hits 等）可能是 int，直接赋给 String
    // 会在 release 模式抛出类型错误导致页面灰屏，统一做安全字符串转换。
    final String title = (_videoDetail!['vod_name'] ?? '').toString();
    final String remarks = (_videoDetail!['vod_remarks'] ?? '').toString();
    final String year = (_videoDetail!['vod_year'] ?? '').toString();
    final String director = (_videoDetail!['vod_director'] ?? '').toString();
    String type = '';
    final dynamic typeRaw =
        _videoDetail?['type_name'] ??
        _videoDetail?['vod_type_name'] ??
        _videoDetail?['typeName'] ??
        _videoDetail?['vod_class'];
    if (typeRaw != null && typeRaw.toString().trim().isNotEmpty) {
      type = typeRaw.toString().trim();
    } else {
      final dynamic t = _videoDetail?['type'];
      if (t is Map) {
        type = (t['type_name'] ?? t['name'] ?? '').toString().trim();
      } else if (t != null &&
          t.toString().trim().isNotEmpty &&
          int.tryParse(t.toString().trim()) == null) {
        type = t.toString().trim();
      }
    }
    final String status = (_videoDetail!['vod_remarks'] ?? '').toString();
    final String content = (_videoDetail!['vod_content'] ?? '').toString();
    final String pic = MobileApi.instance.imageUrl(
      (_videoDetail?['vod_pic'] ?? '').toString(),
    );
    final episodesCount = _currentPlayFromIndex < _playUrlsList.length
        ? _playUrlsList[_currentPlayFromIndex].length
        : 0;

    Widget actionItem({
      IconData? icon,
      Widget? iconWidget,
      required String label,
      required VoidCallback onTap,
      VoidCallback? onLongPress,
      Color? iconColor,
      Color? bgColor,
    }) {
      final ic = iconColor ?? const Color(0xFF374151);
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: bgColor ?? const Color(0xFFF3F5F8),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: iconWidget ?? Icon(icon, size: 21, color: ic),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF6B7280),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      color: Colors.transparent,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomAdWidget(
            position: 4,
            height: 80,
            margin: const EdgeInsets.only(bottom: 10),
          ),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 96,
                        height: 136,
                        child: pic.isNotEmpty
                            ? Image.network(
                                pic,
                                fit: BoxFit.cover,
                                // 详情封面可能达到 4K，限制解码尺寸避免进页卡顿。
                                cacheWidth:
                                    (96 *
                                            MediaQuery.devicePixelRatioOf(
                                              context,
                                            ))
                                        .round()
                                        .clamp(96, 384),
                                errorBuilder: (_, __, ___) => Container(
                                  color: const Color(0xFFF0F2F5),
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    AppIcons.poster,
                                    color: Color(0xFFBFC5CE),
                                    size: 30,
                                  ),
                                ),
                              )
                            : Container(
                                color: const Color(0xFFF0F2F5),
                                alignment: Alignment.center,
                                child: const Icon(
                                  AppIcons.poster,
                                  color: Color(0xFFBFC5CE),
                                  size: 30,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: 20,
                                    height: 1.25,
                                    fontWeight: FontWeight.w800,
                                    color: textMain,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () => _showBlurbDetailBottomSheet(
                                  title,
                                  content,
                                  year,
                                  director,
                                  status,
                                  type,
                                  _averageScore,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '详情',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: textSub,
                                      ),
                                    ),
                                    Icon(
                                      AppIcons.next,
                                      size: 18,
                                      color: textSub,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (type.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accentSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    type,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: accent,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              if (remarks.isNotEmpty)
                                Text(
                                  remarks,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textSub,
                                  ),
                                ),
                              if (episodesCount > 0 &&
                                  (remarks.isEmpty ||
                                      !RegExp(r'\d+\s*集|全$|完结|更新')
                                          .hasMatch(remarks)))
                                Text(
                                  '共$episodesCount集',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textSub,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            (_watchingCount != null && _watchingCount! > 0)
                                ? '$_watchingCount 人在看'
                                : (content.isNotEmpty
                                      ? content
                                            .replaceAll(RegExp(r'<[^>]*>'), '')
                                            .trim()
                                      : (year.isNotEmpty ? year : '精彩内容持续更新')),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: textSub),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 4,
                  runSpacing: 8,
                  children: [
                    actionItem(
                      iconWidget: const _SourceSwitchIcon(
                        size: 22,
                        color: Color(0xFF374151),
                      ),
                      label: '换源',
                      onTap: _showSourceSwitchSheet,
                    ),
                    actionItem(
                      icon: _isLiked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      label: _isLiked ? '已赞' : '点赞',
                      iconColor: _isLiked
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF374151),
                      bgColor: _isLiked
                          ? const Color(0xFFFEECEC)
                          : const Color(0xFFF3F5F8),
                      onTap: _toggleLike,
                    ),
                    actionItem(
                      icon: _isFavorited
                          ? AppIcons.favoriteOn
                          : AppIcons.favoriteOff,
                      label: _isFavorited ? '已收藏' : '收藏',
                      iconColor: _isFavorited
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFF374151),
                      bgColor: _isFavorited
                          ? const Color(0xFFFFF8E8)
                          : const Color(0xFFF3F5F8),
                      onTap: _toggleFavorite,
                    ),
                    actionItem(
                      icon: AppIcons.download,
                      label: '下载',
                      onTap: _showDownloadSheet,
                    ),
                    if (MobileApi.cachedModuleConfig?['watch_together'] !=
                        false)
                      actionItem(
                        icon: AppIcons.watchTogether,
                        label: '建房间',
                        onTap: _showCreateWatchRoomDialog,
                        onLongPress: _browseWatchRooms,
                      ),
                    actionItem(
                      icon: AppIcons.share,
                      label: '分享',
                      onTap: _shareVideo,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: accentSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        AppIcons.playCircle,
                        size: 16,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '播放源',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textMain,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '共$episodesCount集',
                      style: TextStyle(fontSize: 12, color: textSub),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _playFromList.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, idx) {
                      final selected = idx == _currentPlayFromIndex;
                      final count = idx < _playUrlsList.length
                          ? _playUrlsList[idx].length
                          : 0;
                      return GestureDetector(
                        onTap: () {
                          if (!selected) _switchPlayFrom(idx);
                        },
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              margin: const EdgeInsets.only(top: 6, right: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? accentSoft
                                    : const Color(0xFFF5F6F8),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected ? accent : Colors.transparent,
                                  width: 1,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                _playFromList[idx],
                                style: TextStyle(
                                  color: selected
                                      ? accent
                                      : const Color(0xFF4B5563),
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? accent
                                      : const Color(0xFFE5E7EB),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '$count',
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: selected
                                        ? Colors.white
                                        : const Color(0xFF6B7280),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: accentSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        AppIcons.playlist,
                        size: 14,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '选集',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textMain,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: _showEpisodeMoreSheet,
                      child: Row(
                        children: [
                          Text(
                            '展开',
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context).colorScheme.onSurface
                                  .withValues(alpha: 0.6),
                            ),
                          ),
                          Icon(
                            AppIcons.next,
                            size: 18,
                            color: Colors.grey[500],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _currentPlayFromIndex < _playUrlsList.length
                        ? _playUrlsList[_currentPlayFromIndex].length
                        : 0,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, idx) {
                      final selected = idx == _currentEpisodeIndex;
                      final episode = _playUrlsList[_currentPlayFromIndex][idx];
                      return GestureDetector(
                        onTap: () {
                          if (!selected) _switchEpisode(idx);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 84),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? accentSoft
                                : const Color(0xFFF5F6F8),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected ? accent : Colors.transparent,
                              width: 1,
                            ),
                          ),
                          child: selected
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _PlayingWaveIcon(color: accent, size: 14),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        episode['name'] ?? '第${idx + 1}集',
                                        style: const TextStyle(
                                          color: Color(0xFF2FA36B),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                )
                              : Text(
                                  episode['name'] ?? '第${idx + 1}集',
                                  style: const TextStyle(
                                    color: Color(0xFF374151),
                                    fontWeight: FontWeight.w500,
                                    fontSize: 13,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                AdsManager.instance.bannerAdWidget(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showEpisodeMoreSheet() {
    int sheetSourceIndex = _currentPlayFromIndex;
    bool asc = true;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheet) {
            final rawEpisodes = sheetSourceIndex < _playUrlsList.length
                ? _playUrlsList[sheetSourceIndex]
                : const <Map<String, String>>[];
            final episodes = asc ? rawEpisodes : rawEpisodes.reversed.toList();
            int displayToReal(int displayIndex) =>
                asc ? displayIndex : (rawEpisodes.length - 1 - displayIndex);
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 16,
                        right: 10,
                        top: 14,
                        bottom: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            AppIcons.playlist,
                            color: Colors.grey[500],
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: RichText(
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: '选集',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                    ),
                                  ),
                                  TextSpan(
                                    text: '  (更新至第${rawEpisodes.length}集)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey[500],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.grey[100],
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                AppIcons.close,
                                color: Colors.grey[500],
                                size: 18,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_playFromList.isNotEmpty)
                      SizedBox(
                        height: 42,
                        child: Row(
                          children: [
                            Expanded(
                              child: ListView.separated(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                scrollDirection: Axis.horizontal,
                                itemCount: _playFromList.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 10),
                                itemBuilder: (context, idx) {
                                  final selected = idx == sheetSourceIndex;
                                  final count = idx < _playUrlsList.length
                                      ? _playUrlsList[idx].length
                                      : 0;
                                  return GestureDetector(
                                    onTap: () =>
                                        setSheet(() => sheetSourceIndex = idx),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Container(
                                          margin: const EdgeInsets.only(
                                            top: 6,
                                            right: 6,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: selected
                                                ? Colors.white
                                                : const Color(0xFFF3F4F6),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color: selected
                                                  ? _primaryColor
                                                  : Colors.transparent,
                                              width: 1.2,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            _playFromList[idx],
                                            style: TextStyle(
                                              color: selected
                                                  ? Colors.black87
                                                  : Colors.grey[600],
                                              fontSize: 13,
                                              fontWeight: selected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          right: 0,
                                          top: 0,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                              vertical: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? _primaryColor
                                                  : const Color(0xFFE5E7EB),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              '$count',
                                              style: TextStyle(
                                                fontSize: 9,
                                                color: selected
                                                    ? Colors.white
                                                    : Colors.grey[700],
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                            GestureDetector(
                              onTap: () => setSheet(() => asc = !asc),
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  right: 16,
                                  left: 4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      asc
                                          ? AppIcons.arrowUp
                                          : AppIcons.arrowDown,
                                      size: 14,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.7),
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      asc ? '正序' : '倒序',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.7),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Container(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.58,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: GridView.builder(
                        shrinkWrap: true,
                        physics: const ClampingScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 4,
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 2.2,
                            ),
                        itemCount: episodes.length,
                        itemBuilder: (context, idx) {
                          final realIdx = displayToReal(idx);
                          final selected =
                              realIdx == _currentEpisodeIndex &&
                              sheetSourceIndex == _currentPlayFromIndex;
                          final isCurrent = selected;
                          final episode = episodes[idx];
                          return GestureDetector(
                            onTap: () {
                              Navigator.pop(context);
                              if (sheetSourceIndex != _currentPlayFromIndex) {
                                _switchPlayFrom(sheetSourceIndex).then((_) {
                                  if (mounted &&
                                      realIdx != _currentEpisodeIndex)
                                    _switchEpisode(realIdx);
                                });
                              } else if (!selected) {
                                _switchEpisode(realIdx);
                              }
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.white
                                    : const Color(0xFFF3F4F6),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? _primaryColor
                                      : Colors.transparent,
                                  width: 1.2,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Stack(
                                children: [
                                  Center(
                                    child: Text(
                                      episode['name'] ?? '第${realIdx + 1}集',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: selected
                                            ? Colors.black87
                                            : Colors.grey[700],
                                        fontSize: 14,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (isCurrent)
                                    Positioned(
                                      right: 6,
                                      bottom: 4,
                                      child: _PlayingWaveIcon(
                                        color: _primaryColor,
                                        size: 12,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // 详情弹窗
  void _showBlurbDetailBottomSheet(
    String title,
    String content,
    String year,
    String director,
    String status,
    String type,
    double? score,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          minChildSize: 0.3,
          maxChildSize: 0.95,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF1E2238)
                    : kGlassSurfaceLight,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 顶部标题和关闭按钮
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.blue,
                              shape: BoxShape.circle,
                            ),
                            padding: EdgeInsets.all(6),
                            child: Icon(
                              AppIcons.close,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 评分
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '评分：',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Icon(AppIcons.star, color: Color(0xFFF2C6B4), size: 18),
                        SizedBox(width: 4),
                        Text(
                          score != null ? score.toStringAsFixed(1) : '-',
                          style: TextStyle(
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 年份
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '年份：',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          year,
                          style: TextStyle(
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 状态
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '状态：',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          status,
                          style: TextStyle(
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 分类
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '分类：',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          type,
                          style: TextStyle(
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 详情标题
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '详情',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 详情内容
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 0,
                      ),
                      children: [
                        Text(
                          content.isNotEmpty ? content : '暂无详情',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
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

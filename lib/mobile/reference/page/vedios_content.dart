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
                            const CustomAdWidget(position: 4, height: 80),
                            _buildVideoInfo(),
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

  // 构建视频信息区域（旧版布局，重写实现）
  Widget _buildVideoInfo() {
    final d = _videoDetail;
    if (d == null) return const SizedBox.shrink();

    const accent = Color(0xFF1677FF);
    const accentSoft = Color(0xFFEAF2FF);
    final scheme = Theme.of(context).colorScheme;
    final cardBg = scheme.surface;
    final textMain = scheme.onSurface;
    final textSub = scheme.onSurfaceVariant;

    String sv(dynamic v) => (v ?? '').toString().trim();
    final title = sv(d['vod_name']);
    final remarks = sv(d['vod_remarks']);
    final year = sv(d['vod_year']);
    final director = sv(d['vod_director']);
    final type = sv(d['type_name']).isNotEmpty
        ? sv(d['type_name'])
        : sv(d['vod_class']);
    final content = sv(d['vod_content'])
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .trim();
    final pic = MobileApi.instance.imageUrl(sv(d['vod_pic']));
    final episodesCount = _currentPlayFromIndex < _playUrlsList.length
        ? _playUrlsList[_currentPlayFromIndex].length
        : 0;

    Widget pill(String text, {required Color bg, required Color fg}) =>
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(text, style: TextStyle(fontSize: 11, color: fg)),
        );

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
                child: iconWidget ?? Icon(icon, color: ic, size: 22),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
              ),
            ],
          ),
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
              color: cardBg,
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
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 76,
                        height: 104,
                        child: pic.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: pic,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) =>
                                    Container(color: Colors.black12),
                              )
                            : Container(color: Colors.black12),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: _showIntroSheet,
                            borderRadius: BorderRadius.circular(6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    title.isEmpty ? '未命名影片' : title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                      color: textMain,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '简介',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: textSub,
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right,
                                        size: 18,
                                        color: textSub,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (type.isNotEmpty)
                                pill(type, bg: accentSoft, fg: accent),
                              if (remarks.isNotEmpty)
                                Text(
                                  remarks,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textSub,
                                  ),
                                ),
                              if (year.isNotEmpty)
                                Text(
                                  year,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textSub,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            content.isNotEmpty
                                ? content
                                : (director.isNotEmpty
                                      ? '导演：$director'
                                      : '精彩内容'),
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
                Row(
                  children: [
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
              color: cardBg,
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
                    const Icon(
                      Icons.play_circle_outline,
                      color: accent,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '播放源',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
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
                            style: TextStyle(fontSize: 13, color: textSub),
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
                const SizedBox(height: 14),
                if (_playFromList.isEmpty)
                  Text('暂无播放源', style: TextStyle(fontSize: 13, color: textSub))
                else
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
                                    color: selected
                                        ? accent
                                        : Colors.transparent,
                                    width: 1.2,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  _playFromList[idx],
                                  style: TextStyle(
                                    color: selected
                                        ? accent
                                        : const Color(0xFF4B5563),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 0,
                                top: 0,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '$count',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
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
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.format_list_numbered,
                      color: accent,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '选集',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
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
                            style: TextStyle(fontSize: 13, color: textSub),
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
                const SizedBox(height: 14),
                if (episodesCount == 0)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '暂无选集',
                      style: TextStyle(fontSize: 13, color: textSub),
                    ),
                  )
                else
                  SizedBox(
                    height: 44,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: episodesCount,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, idx) {
                        final selected = idx == _currentEpisodeIndex;
                        final ep = _playUrlsList[_currentPlayFromIndex][idx];
                        final name = (ep['name'] ?? '${idx + 1}').toString();
                        return GestureDetector(
                          onTap: () {
                            if (!selected) _switchEpisode(idx);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                            constraints: const BoxConstraints(minWidth: 84),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? accentSoft
                                  : const Color(0xFFF5F6F8),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selected ? accent : Colors.transparent,
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 180),
                                  switchInCurve: Curves.easeOut,
                                  switchOutCurve: Curves.easeIn,
                                  child: selected
                                      ? Padding(
                                          key: ValueKey('playing_$idx'),
                                          padding: const EdgeInsets.only(
                                            right: 4,
                                          ),
                                          child: Icon(
                                            Icons.play_arrow_rounded,
                                            size: 14,
                                            color: accent,
                                          ),
                                        )
                                      : SizedBox.shrink(
                                          key: ValueKey('idle_$idx'),
                                        ),
                                ),
                                Flexible(
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: selected
                                          ? accent
                                          : const Color(0xFF374151),
                                      fontWeight: selected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          const CustomAdWidget(position: 3, height: 80),
          const SizedBox(height: 12),
          _buildRelatedVideos(),
          const SizedBox(height: 12),
          AdsManager.instance.nativeAdWidget(viewWidth: 360, viewHeight: 140),
          AdsManager.instance.contentAdWidget(width: 360, height: 220),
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
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          const Spacer(),
                          GestureDetector(
                            onTap: () => setSheet(() => asc = !asc),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  asc ? AppIcons.arrowUp : AppIcons.arrowDown,
                                  size: 14,
                                  color: Theme.of(context).colorScheme.onSurface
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

  void _showIntroSheet() {
    final d = _videoDetail;
    if (d == null) return;
    String sv(dynamic v) => (v ?? '').toString().trim();
    String cleanText(String v) => v
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .trim();
    String norm(String v) => cleanText(v);

    final title = norm(sv(d['vod_name']).isEmpty ? '未命名影片' : sv(d['vod_name']));
    final pic = MobileApi.instance.imageUrl(sv(d['vod_pic']));
    final year = norm(sv(d['vod_year']));
    final area = norm(sv(d['vod_area']));
    final lang = norm(sv(d['vod_lang']));
    final typeName = norm(
      sv(d['type_name']).isNotEmpty ? sv(d['type_name']) : sv(d['vod_class']),
    );
    final remarks = norm(sv(d['vod_remarks']));
    final scoreRaw = sv(d['vod_score']);
    final score = double.tryParse(scoreRaw);
    final actorRaw = norm(sv(d['vod_actor']));
    final directorRaw = norm(sv(d['vod_director']));
    final content = norm(sv(d['vod_content']));
    final tags = typeName
        .split(RegExp(r'[/,，、\s]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .take(4)
        .toList();
    // 保持原顺序但去重
    final seen = <String>{};
    final metaOrdered = <String>[];
    for (final item in [
      if (typeName.isNotEmpty) typeName,
      if (year.isNotEmpty) year,
      if (area.isNotEmpty) area,
      if (lang.isNotEmpty) lang,
    ]) {
      if (seen.add(item)) metaOrdered.add(item);
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        final bg = scheme.surface;
        final textMain = scheme.onSurface;
        final textSub = scheme.onSurfaceVariant;
        final maxH = MediaQuery.of(ctx).size.height * 0.82;
        return SafeArea(
          top: false,
          child: Container(
            constraints: BoxConstraints(maxHeight: maxH),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
                  child: Row(
                    children: [
                      Text(
                        '简介',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: textMain,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: Icon(Icons.close, color: textSub),
                        tooltip: '关闭',
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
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
                                height: 132,
                                child: pic.isNotEmpty
                                    ? CachedNetworkImage(
                                        imageUrl: pic,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, __, ___) =>
                                            Container(color: Colors.black12),
                                      )
                                    : Container(
                                        color: Colors.black12,
                                        child: Icon(
                                          Icons.movie_outlined,
                                          color: textSub,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: SizedBox(
                                height: 132,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: textMain,
                                        height: 1.25,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      metaOrdered.join(' / '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: textSub,
                                      ),
                                    ),
                                    const Spacer(),
                                    if (remarks.isNotEmpty)
                                      Text(
                                        remarks,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: textSub,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            if (score != null && score > 0) ...[
                              const SizedBox(width: 10),
                              Container(
                                width: 1,
                                height: 72,
                                color: Colors.black12,
                              ),
                              const SizedBox(width: 10),
                              Column(
                                children: [
                                  Text(
                                    score.toStringAsFixed(1),
                                    style: const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFE88A1A),
                                      height: 1.0,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  _buildScoreStars(score),
                                ],
                              ),
                            ],
                          ],
                        ),
                        if (tags.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: tags
                                .map(
                                  (t) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainerHighest
                                          .withValues(alpha: 0.6),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Text(
                                      t,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: textMain,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 16),
                        if (directorRaw.isNotEmpty)
                          _introMetaLine('导演', directorRaw, textMain, textSub),
                        if (actorRaw.isNotEmpty)
                          _introMetaLine('主演', actorRaw, textMain, textSub),
                        if (directorRaw.isNotEmpty || actorRaw.isNotEmpty)
                          const SizedBox(height: 10),
                        Text(
                          '简介',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: textMain,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          content.isNotEmpty ? content : '暂无简介',
                          style: TextStyle(
                            fontSize: 14,
                            color: textSub,
                            height: 1.75,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildScoreStars(double score) {
    final v = (score / 2).clamp(0.0, 5.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final diff = v - i;
        final icon = diff >= 1
            ? Icons.star_rounded
            : (diff >= 0.5
                  ? Icons.star_half_rounded
                  : Icons.star_border_rounded);
        return Icon(icon, size: 14, color: const Color(0xFFE88A1A));
      }),
    );
  }

  Widget _introMetaLine(
    String label,
    String value,
    Color textMain,
    Color textSub,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 42,
            child: Text(label, style: TextStyle(fontSize: 13, color: textSub)),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 13, color: textMain, height: 1.5),
            ),
          ),
        ],
      ),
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

part of 'drama_page.dart';

class DramaDetailPage extends StatefulWidget {
  const DramaDetailPage({
    super.key,
    required this.vodId,
    this.initialEpisodeIndex,
    this.initialPlayFrom,
    this.initialSourceIndex,
    this.initialPositionSeconds = 0,
    this.initialDetail,
    this.openEpisodePicker = false,
  });

  final int vodId;
  final int? initialEpisodeIndex;
  final String? initialPlayFrom;
  final int? initialSourceIndex;
  final int initialPositionSeconds;
  final VideoDetail? initialDetail;
  final bool openEpisodePicker;

  @override
  State<DramaDetailPage> createState() => _DramaDetailPageState();
}

class _DramaDetailPageState extends State<DramaDetailPage> {
  final _api = MobileApi.instance;
  final PageController _pageController = PageController();
  VideoDetail? _detail;

  // Danmaku settings (aligned with video player)
  bool _danmakuOn = true;
  double _danmakuOpacity = 1.0;
  double _danmakuArea = 1.0;
  double _danmakuFontSize = 18.0;
  double _danmakuStrokeWidth = 1.0;
  double _danmakuDuration = 10.0;
  bool _loading = true;
  String? _error;
  int _sourceIndex = 0;
  int _activeIndex = 0;
  int _currentPositionSeconds = 0;
  bool _didOpenEpisodePicker = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final initialDetail = widget.initialDetail;
    if (initialDetail != null) {
      _applyDetail(initialDetail);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _api.fetchDramaVideoDetail(widget.vodId);
      if (!mounted) return;
      await legacy_user.UserStore().loadWatchHistory();
      _applyDetail(detail);
      // 本地无有效进度时回退服务端历史（可挽回被 0 覆盖前的记录）
      if (_currentPositionSeconds <= 0) {
        try {
          final server = await _api.fetchHistoryItem(
            vodId: widget.vodId,
            mid: 13,
            episodeIndex: _activeIndex,
          );
          if (!mounted) return;
          if (server != null && server.progress > 0) {
            final newIndex = server.episodeIndex >= 0
                ? server.episodeIndex
                : _activeIndex;
            setState(() {
              _currentPositionSeconds = server.progress;
              _activeIndex = newIndex;
            });
            if (_pageController.hasClients) {
              _pageController.jumpToPage(newIndex);
            }
          }
        } catch (_) {}
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _applyDetail(VideoDetail detail) {
    // 未显式传入历史参数时，从本地观看记录恢复
    int? histEp;
    String? histFrom;
    int histPos = 0;
    final hasExplicit =
        widget.initialEpisodeIndex != null ||
        widget.initialPlayFrom != null ||
        widget.initialPositionSeconds > 0;
    for (final h in legacy_user.UserStore().watchHistory) {
      if (h.mid == 13 && h.videoId == widget.vodId.toString()) {
        histEp = h.episodeIndex;
        histFrom = h.playFrom;
        histPos = h.positionSeconds;
        break;
      }
    }
    if (hasExplicit) {
      // 显式参数优先，但若进度为 0 可回退本地记录
      if ((widget.initialEpisodeIndex ?? histEp) != histEp) {
        // 不同集不强行复用位置
        if (widget.initialPositionSeconds <= 0) histPos = 0;
      }
    }

    var sourceIndex = widget.initialSourceIndex ?? 0;
    final wantedFrom = widget.initialPlayFrom ?? histFrom;
    if (wantedFrom != null) {
      final byCode = detail.playSources.indexWhere((s) => s.code == wantedFrom);
      if (byCode >= 0) sourceIndex = byCode;
    }
    if (detail.playSources.isEmpty)
      sourceIndex = 0;
    else
      sourceIndex = sourceIndex.clamp(0, detail.playSources.length - 1);
    final episodes = detail.playSources.isEmpty
        ? const []
        : detail.playSources[sourceIndex].episodes;
    final initial = ((widget.initialEpisodeIndex ?? histEp) ?? 0).clamp(
      0,
      episodes.isEmpty ? 0 : episodes.length - 1,
    );
    final initialPos = widget.initialPositionSeconds > 0
        ? widget.initialPositionSeconds
        : histPos;
    setState(() {
      _detail = detail;
      _sourceIndex = sourceIndex;
      _activeIndex = initial;
      _currentPositionSeconds = initialPos;
      _loading = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (initial > 0 && _pageController.hasClients) {
        _pageController.jumpToPage(initial);
      }
    });
    if (widget.openEpisodePicker && !_didOpenEpisodePicker) {
      _didOpenEpisodePicker = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showEpisodePicker();
      });
    }
  }

  Future<void> _switchSource() async {
    final detail = _detail;
    if (detail == null || detail.playSources.isEmpty) return;
    final current = _sourceIndex.clamp(0, detail.playSources.length - 1);
    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Text(
                    '选择播放源',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF999999),
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFF0F0F0)),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: detail.playSources.length,
                    separatorBuilder: (context, index) =>
                        const Divider(height: 1, color: Color(0xFFF0F0F0)),
                    itemBuilder: (_, i) {
                      final source = detail.playSources[i];
                      final active = i == current;
                      final name =
                          (source.show.isNotEmpty && source.show != source.code)
                          ? source.show
                          : (source.note.isNotEmpty
                                ? source.note
                                : '线路${i + 1}');
                      return InkWell(
                        onTap: () => Navigator.of(ctx).pop(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                name,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 16,
                                  color: active
                                      ? const Color(0xFF1677FF)
                                      : const Color(0xFF222222),
                                  fontWeight: active
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '共${source.episodes.length}集',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF888888),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
    if (selected == null || selected == current || !mounted) return;
    final episodes = detail.playSources[selected].episodes;
    final newIndex = _activeIndex.clamp(
      0,
      episodes.isEmpty ? 0 : episodes.length - 1,
    );
    setState(() {
      _sourceIndex = selected;
      _activeIndex = newIndex;
      _currentPositionSeconds = 0;
    });
    if (_pageController.hasClients) {
      _pageController.jumpToPage(newIndex);
    }
  }

  Future<void> _showEpisodePicker() async {
    final detail = _detail;
    if (detail == null || detail.playSources.isEmpty) return;
    final source = detail
        .playSources[_sourceIndex.clamp(0, detail.playSources.length - 1)];
    final total = source.episodes.length;
    int tabIndex = 1; // 0简介 1选集
    int rangeStart = (((_activeIndex) ~/ 30) * 30) + 1;
    bool favorite = false;
    try {
      favorite = await _api.isFavorite(detail.item.id, mid: AppConfig.dramaMid);
    } catch (_) {}

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final ranges = <int>[for (int i = 1; i <= total; i += 30) i];
          if (ranges.isEmpty) ranges.add(1);
          if (!ranges.contains(rangeStart)) rangeStart = ranges.first;
          final end = (rangeStart + 29).clamp(1, total == 0 ? 1 : total);
          final count = total == 0 ? 0 : (end - rangeStart + 1);

          Widget tab(String label, int idx) {
            final selected = tabIndex == idx;
            return GestureDetector(
              onTap: () => setSheet(() => tabIndex = idx),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    color: selected ? const Color(0xFF111111) : const Color(0xFF999999),
                  ),
                ),
              ),
            );
          }

          final intro = detail.content.trim().isNotEmpty
              ? detail.content.trim()
              : (detail.blurb.trim().isNotEmpty ? detail.blurb.trim() : '暂无简介');

          return Container(
            height: MediaQuery.of(sheetContext).size.height * 0.68,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 8, bottom: 10),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD8D8D8),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          detail.item.pic,
                          width: 54,
                          height: 72,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 54,
                            height: 72,
                            color: const Color(0xFFF2F2F2),
                            child: const Icon(Icons.movie, color: Colors.black26),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    detail.item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF111111),
                                    ),
                                  ),
                                ),
                                const Icon(Icons.chevron_right, color: Colors.black45, size: 20),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '全$total集',
                              style: const TextStyle(fontSize: 13, color: Color(0xFF999999)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [tab('简介', 0), const SizedBox(width: 24), tab('选集', 1)]),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: tabIndex == 0
                      ? ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                          children: [
                            Text(
                              intro,
                              style: const TextStyle(fontSize: 15, height: 1.65, color: Color(0xFF222222)),
                            ),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                          children: [
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final r in ranges)
                                    GestureDetector(
                                      onTap: () => setSheet(() => rangeStart = r),
                                      behavior: HitTestBehavior.opaque,
                                      child: Padding(
                                        padding: const EdgeInsets.only(right: 28, top: 6, bottom: 10),
                                        child: Text(
                                          '$r-${(r + 29).clamp(1, total == 0 ? 1 : total)}',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: r == rangeStart ? FontWeight.w700 : FontWeight.w400,
                                            color: r == rangeStart ? const Color(0xFF111111) : const Color(0xFF999999),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: count,
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 6,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                childAspectRatio: 1.0,
                              ),
                              itemBuilder: (context, i) {
                                final ep = rangeStart + i;
                                final actualIndex = ep - 1;
                                final selected = actualIndex == _activeIndex;
                                return GestureDetector(
                                  onTap: () {
                                    Navigator.of(sheetContext).pop();
                                    _pageController.animateToPage(
                                      actualIndex,
                                      duration: const Duration(milliseconds: 250),
                                      curve: Curves.easeOut,
                                    );
                                  },
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: selected ? const Color(0xFFFFF0E5) : const Color(0xFFF5F6F8),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Text(
                                          '$ep',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                                            color: selected ? const Color(0xFFF58220) : const Color(0xFF222222),
                                          ),
                                        ),
                                        if (selected)
                                          const Positioned(
                                            top: 4,
                                            right: 5,
                                            child: Icon(Icons.graphic_eq, size: 12, color: Color(0xFFF58220)),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                ),
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: Color(0xFFF0F0F0))),
                    ),
                    child: Center(
                      child: SizedBox(
                        width: 200,
                        height: 44,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF58220),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () async {
                            if (!Session.instance.isLoggedIn) {
                              if (!mounted) return;
                              LoginPage.open(context);
                              return;
                            }
                            final next = !favorite;
                            setSheet(() => favorite = next);
                            try {
                              await _api.toggleFavorite(
                                vodId: detail.item.id,
                                favorite: next,
                                mid: AppConfig.dramaMid,
                              );
                            } catch (_) {
                              if (ctx.mounted) setSheet(() => favorite = !next);
                            }
                          },
                          icon: Icon(favorite ? Icons.star : Icons.star_border, size: 20),
                          label: Text(
                            favorite ? '已收藏' : '收藏',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Map<String, dynamic> _result() => {
    'sourceIndex': _sourceIndex,
    'episodeIndex': _activeIndex,
    'positionSeconds': _currentPositionSeconds,
  };

  void _pop() {
    Navigator.of(context).pop(_result());
  }

  void _showDanmakuSettings() {
    final areaValues = [0.0, 0.25, 0.5, 0.75, 1.0];
    final areaLabels = ['0%', '1/4', '1/2', '3/4', '全屏'];
    final sizeValues = [16.0, 17.0, 18.0, 19.0, 20.0, 21.0];
    final sizeLabels = ['16', '17', '18', '19', '20', '21'];
    final strokeValues = [0.8, 1.0, 1.5];
    final strokeLabels = ['纤细', '适中', '粗体'];
    final speedValues = [18.0, 14.0, 10.0, 7.0, 5.0];
    final speedLabels = ['缓慢', '较慢', '适中', '较快', '极快'];
    int nearestIndex(List<double> values, double v) {
      int idx = 0;
      double minDiff = double.infinity;
      for (int i = 0; i < values.length; i++) {
        final d = (values[i] - v).abs();
        if (d < minDiff) {
          minDiff = d;
          idx = i;
        }
      }
      return idx;
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        double opacity = _danmakuOpacity;
        double areaValue = _danmakuArea;
        double sizeValue = _danmakuFontSize;
        double strokeValue = _danmakuStrokeWidth;
        double speedValue = _danmakuDuration;
        bool danmakuOn = _danmakuOn;
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            Widget sliderRow(
              String label,
              double value,
              double min,
              double max,
              ValueChanged<double> onChanged, {
              String? suffix,
            }) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 80,
                      child: Text(
                        label,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(ctx).copyWith(
                          activeTrackColor: const Color(0xFFFF6B2C),
                          inactiveTrackColor: Colors.white24,
                          thumbColor: const Color(0xFFFF6B2C),
                          overlayColor: const Color(0x33FF6B2C),
                        ),
                        child: Slider(
                          value: value,
                          min: min,
                          max: max,
                          onChanged: onChanged,
                        ),
                      ),
                    ),
                    if (suffix != null)
                      Text(suffix, style: const TextStyle(color: Colors.white)),
                  ],
                ),
              );
            }

            Widget stepRow(
              String label,
              List<double> values,
              List<String> labels,
              double current,
              ValueChanged<double> onPick,
            ) {
              final idx = nearestIndex(values, current);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 80,
                      child: Text(
                        label,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(ctx).copyWith(
                          activeTrackColor: const Color(0xFFFF6B2C),
                          inactiveTrackColor: Colors.white24,
                          thumbColor: const Color(0xFFFF6B2C),
                          overlayColor: const Color(0x33FF6B2C),
                        ),
                        child: Slider(
                          value: idx.toDouble(),
                          min: 0,
                          max: (values.length - 1).toDouble(),
                          divisions: values.length - 1,
                          onChanged: (v) => onPick(values[v.round()]),
                        ),
                      ),
                    ),
                    Text(
                      labels[idx],
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              );
            }

            return Container(
              decoration: const BoxDecoration(
                color: Color(0xF21C1C1E),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                10,
                20,
                16 + MediaQuery.of(ctx).padding.bottom,
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '弹幕设置',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            setSheet(() => danmakuOn = !danmakuOn);
                            setState(() => _danmakuOn = !_danmakuOn);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 44,
                            height: 24,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: danmakuOn
                                  ? const Color(0xFFFF6B2C)
                                  : const Color(0xFFD8DCE1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: AnimatedAlign(
                              duration: const Duration(milliseconds: 180),
                              alignment: danmakuOn
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.15,
                                      ),
                                      blurRadius: 2,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    stepRow('显示区域', areaValues, areaLabels, areaValue, (v) {
                      setSheet(() => areaValue = v);
                      setState(() => _danmakuArea = v);
                    }),
                    sliderRow('不透明度', opacity, 0.2, 1.0, (v) {
                      setSheet(() => opacity = v);
                      setState(() => _danmakuOpacity = v);
                    }, suffix: '${(opacity * 100).toInt()}%'),
                    stepRow('弹幕大小', sizeValues, sizeLabels, sizeValue, (v) {
                      setSheet(() => sizeValue = v);
                      setState(() => _danmakuFontSize = v);
                    }),
                    stepRow('弹幕粗细', strokeValues, strokeLabels, strokeValue, (
                      v,
                    ) {
                      setSheet(() => strokeValue = v);
                      setState(() => _danmakuStrokeWidth = v);
                    }),
                    stepRow('弹幕速度', speedValues, speedLabels, speedValue, (v) {
                      setSheet(() => speedValue = v);
                      setState(() => _danmakuDuration = v);
                    }),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton(
                        onPressed: () {
                          setSheet(() {
                            opacity = 1.0;
                            areaValue = 1.0;
                            sizeValue = 18.0;
                            strokeValue = 1.0;
                            speedValue = 10.0;
                          });
                          setState(() {
                            _danmakuOpacity = 1.0;
                            _danmakuArea = 1.0;
                            _danmakuFontSize = 18.0;
                            _danmakuStrokeWidth = 1.0;
                            _danmakuDuration = 10.0;
                          });
                        },
                        child: const Text(
                          '恢复默认',
                          style: TextStyle(
                            color: Color(0xFF8C9199),
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showTopMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          decoration: BoxDecoration(
            color: const Color(0xF21A1A1A),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.swap_horiz_rounded,
                  color: Colors.white,
                ),
                title: const Text(
                  '切换播放源',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.of(ctx).pop('source'),
              ),
              const Divider(height: 1, color: Colors.white12),
              ListTile(
                leading: const Icon(Icons.list_rounded, color: Colors.white),
                title: const Text('选集', style: TextStyle(color: Colors.white)),
                onTap: () => Navigator.of(ctx).pop('episodes'),
              ),
              const Divider(height: 1, color: Colors.white12),
              ListTile(
                leading: const Icon(Icons.share_rounded, color: Colors.white),
                title: const Text('分享', style: TextStyle(color: Colors.white)),
                onTap: () => Navigator.of(ctx).pop('share'),
              ),
              const Divider(height: 1, color: Colors.white12),
              ListTile(
                leading: const Icon(
                  Icons.subtitles_outlined,
                  color: Colors.white,
                ),
                title: const Text(
                  '弹幕设置',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.of(ctx).pop('danmaku'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'source':
        await _switchSource();
        break;
      case 'episodes':
        await _showEpisodePicker();
        break;
      case 'share':
        final detail = _detail;
        if (detail == null) return;
        Share.share(
          '${detail.item.name} ${_api.baseUrl}/v1/drama/detail?vod_id=${detail.item.id}',
        );
        break;
      case 'danmaku':
        _showDanmakuSettings();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _pop();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2B1F5C), Color(0xFF1B2F5E), Color(0xFF183B5A)],
            ),
          ),
          child: _loading
              ? const Center(child: AppLoadingGif(size: 56))
              : _error != null || _detail == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error ?? '短剧不存在',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 12),
                        TextButton(onPressed: _load, child: const Text('重试')),
                      ],
                    ),
                  ),
                )
              : _buildPlayer(),
        ),
      ),
    );
  }

  Widget _buildPlayer() {
    final detail = _detail!;
    final sources = detail.playSources;
    final source = sources.isEmpty
        ? null
        : sources[_sourceIndex.clamp(0, sources.length - 1)];
    final episodes = source?.episodes ?? const [];
    if (episodes.isEmpty) {
      return Stack(
        children: [
          const Center(
            child: Text('暂无选集', style: TextStyle(color: Colors.white70)),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 8,
            child: _backButton(),
          ),
        ],
      );
    }
    return Stack(
      children: [
        PageView.builder(
          controller: _pageController,
          scrollDirection: Axis.vertical,
          itemCount: episodes.length,
          onPageChanged: (i) {
            var pos = 0;
            for (final h in legacy_user.UserStore().watchHistory) {
              if (h.mid == 13 &&
                  h.videoId == widget.vodId.toString() &&
                  h.episodeIndex == i) {
                pos = h.positionSeconds;
                break;
              }
            }
            setState(() {
              _activeIndex = i;
              _currentPositionSeconds = pos;
            });
          },
          itemBuilder: (context, index) {
            return _DramaEpisodeView(
              key: ValueKey('ep-${detail.item.id}-${source?.code}-$index'),
              detail: detail,
              sourceIndex: _sourceIndex,
              episodeIndex: index,
              isActive: index == _activeIndex,
              api: _api,
              initialPositionSeconds: (index == _activeIndex)
                  ? _currentPositionSeconds
                  : 0,
              onPositionChanged: (pos) {
                if (index == _activeIndex) _currentPositionSeconds = pos;
              },
              onNext: () {
                if (index + 1 < episodes.length && _pageController.hasClients) {
                  _pageController.animateToPage(
                    index + 1,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                  );
                }
              },
              onOpenEpisodes: _showEpisodePicker,
              onSwitchSource: _switchSource,
              danmakuOn: _danmakuOn,
              danmakuOpacity: _danmakuOpacity,
              danmakuArea: _danmakuArea,
              danmakuFontSize: _danmakuFontSize,
              danmakuStrokeWidth: _danmakuStrokeWidth,
              danmakuDuration: _danmakuDuration,
            );
          },
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          left: 8,
          child: _backButton(),
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          right: 8,
          child: Material(
            color: Colors.black.withValues(alpha: 0.35),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _showTopMenu,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Icon(Icons.more_vert, color: Colors.white, size: 22),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _backButton() {
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _pop,
        child: const SizedBox(
          width: 40,
          height: 40,
          child: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _DramaEpisodeView extends StatefulWidget {
  const _DramaEpisodeView({
    super.key,
    required this.detail,
    required this.sourceIndex,
    required this.episodeIndex,
    required this.isActive,
    required this.api,
    this.initialPositionSeconds = 0,
    this.onPositionChanged,
    required this.onNext,
    required this.onOpenEpisodes,
    this.onSwitchSource,
    this.danmakuOn = true,
    this.danmakuOpacity = 1.0,
    this.danmakuArea = 1.0,
    this.danmakuFontSize = 18.0,
    this.danmakuStrokeWidth = 1.0,
    this.danmakuDuration = 10.0,
  });

  final VideoDetail detail;
  final int sourceIndex;
  final int episodeIndex;
  final bool isActive;
  final MobileApi api;
  final int initialPositionSeconds;
  final ValueChanged<int>? onPositionChanged;
  final VoidCallback onNext;
  final VoidCallback onOpenEpisodes;
  final VoidCallback? onSwitchSource;
  final bool danmakuOn;
  final double danmakuOpacity;
  final double danmakuArea;
  final double danmakuFontSize;
  final double danmakuStrokeWidth;
  final double danmakuDuration;

  @override
  State<_DramaEpisodeView> createState() => _DramaEpisodeViewState();
}

class _DramaEpisodeViewState extends State<_DramaEpisodeView> {
  VlcVideoController? _controller;
  DanmakuController? _danmakuController;
  int _playGeneration = 0;
  bool _loading = false;
  String? _error;
  bool _danmaku = true;
  int _lastHistorySaveSecond = -1;
  int _lastDanmakuSecond = -1;
  List<Map<String, dynamic>> _danmakuItems = const [];
  bool _isPlaying = false;
  bool _userPaused = false;
  final _speed = DramaSpeedController();
  bool _favorite = false;
  bool _liked = false;
  bool _busy = false;
  bool _showHeartAnim = false;
  Timer? _heartAnimTimer;
  final _commentController = TextEditingController();
  @override
  void initState() {
    super.initState();
    _speed.onSpeedChanged = _setSpeed;
    _restoreStatus();
    if (widget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sync();
      });
    }
  }

  @override
  void didUpdateWidget(covariant _DramaEpisodeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.danmakuOpacity != widget.danmakuOpacity ||
        oldWidget.danmakuFontSize != widget.danmakuFontSize ||
        oldWidget.danmakuDuration != widget.danmakuDuration ||
        oldWidget.danmakuStrokeWidth != widget.danmakuStrokeWidth ||
        oldWidget.danmakuArea != widget.danmakuArea ||
        oldWidget.danmakuOn != widget.danmakuOn ||
        oldWidget.isActive != widget.isActive) {
      final dc = _danmakuController;
      if (dc != null) {
        dc.updateOption(
          dc.option.copyWith(
            fontSize: widget.danmakuFontSize,
            duration: widget.danmakuDuration,
            strokeWidth: widget.danmakuStrokeWidth,
            lineHeight: widget.danmakuArea,
          ),
        );
      }
      final canShow = widget.isActive && widget.danmakuOn && _danmaku;
      if (!canShow) {
        _danmakuController?.pause();
        _danmakuController?.clear();
      } else if (_isPlaying) {
        _danmakuController?.resume();
      }
    }
    if (oldWidget.isActive != widget.isActive ||
        oldWidget.episodeIndex != widget.episodeIndex ||
        oldWidget.sourceIndex != widget.sourceIndex) {
      _sync();
      return;
    }
    if (oldWidget.initialPositionSeconds != widget.initialPositionSeconds &&
        widget.initialPositionSeconds > 0) {
      final c = _controller;
      final pos = c?.value.position.inSeconds ?? 0;
      if (c != null && c.value.isInitialized && pos <= 2) {
        final seekTo = widget.initialPositionSeconds;
        unawaited(() async {
          await c.seekTo(Duration(seconds: seekTo));
          await Future<void>.delayed(const Duration(milliseconds: 1200));
          if (!mounted) return;
          final c2 = _controller;
          if (c2 == null || !c2.value.isInitialized) return;
          final p2 = c2.value.position.inSeconds;
          if (p2 < (seekTo - 5) && p2 < 5) {
            await c2.seekTo(Duration(seconds: seekTo));
          }
        }());
      }
    }
  }

  @override
  void dispose() {
    _speed.onSpeedChanged = null;
    _speed.dispose();
    _heartAnimTimer?.cancel();
    _saveWatchProgress();
    _playGeneration++;
    _controller?.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _restoreStatus() async {
    try {
      final values = await Future.wait<bool>([
        widget.api.isFavorite(widget.detail.item.id, mid: AppConfig.dramaMid),
        widget.api.isLiked(widget.detail.item.id, mid: AppConfig.dramaMid),
      ]);
      if (mounted)
        setState(() {
          _favorite = values[0];
          _liked = values[1];
        });
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    if (!Session.instance.isLoggedIn) {
      if (!mounted) return;
      LoginPage.open(context);
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _favorite = !_favorite;
    });
    try {
      await widget.api.toggleFavorite(
        vodId: widget.detail.item.id,
        favorite: _favorite,
        mid: AppConfig.dramaMid,
      );
    } catch (_) {
      if (mounted) setState(() => _favorite = !_favorite);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleLike() async {
    if (!Session.instance.isLoggedIn) {
      if (!mounted) return;
      LoginPage.open(context);
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _liked = !_liked;
    });
    try {
      await widget.api.toggleLike(
        vodId: widget.detail.item.id,
        like: _liked,
        mid: AppConfig.dramaMid,
      );
    } catch (_) {
      if (mounted) setState(() => _liked = !_liked);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onDoubleTapLike() async {
    // 双击只点赞，不取消点赞
    _heartAnimTimer?.cancel();
    setState(() => _showHeartAnim = true);
    _heartAnimTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _showHeartAnim = false);
    });
    if (_liked || _busy) return;
    setState(() {
      _busy = true;
      _liked = true;
    });
    try {
      await widget.api.toggleLike(
        vodId: widget.detail.item.id,
        like: true,
        mid: AppConfig.dramaMid,
      );
    } catch (_) {
      if (mounted) setState(() => _liked = false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _formatCommentTime(int ts) {
    if (ts <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 7) return '${diff.inDays}天前';
    String two(int n) => n.toString().padLeft(2, '0');
    if (dt.year == now.year) return '${two(dt.month)}-${two(dt.day)}';
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}';
  }

  Future<void> _openComments() async {
    try {
      final comments = await widget.api.fetchComments(
        widget.detail.item.id,
        mid: AppConfig.dramaMid,
      );
      if (!mounted) return;
      int tabIndex = 0;
      final likedIds = <int>{};
      final likeCounts = <int, int>{
        for (final c in comments.items) c.id: c.likes,
      };
      final reviewItems = <Map<String, dynamic>>[];
      final likedReviewIds = <int>{};
      bool reviewsLoaded = false;
      bool loadingReviews = false;
      int reviewTotal = 0;
      double? reviewScore;
      final reviewController = TextEditingController();

      Future<void> loadReviews(StateSetter setSheet) async {
        if (loadingReviews || reviewsLoaded) return;
        loadingReviews = true;
        setSheet(() {});
        try {
          final page = await widget.api.fetchReviews(
            widget.detail.item.id,
            page: 1,
            limit: 30,
            mid: AppConfig.dramaMid,
          );
          reviewItems
            ..clear()
            ..addAll(page.items.map((e) => Map<String, dynamic>.from(e)));
          reviewTotal = page.total;
          reviewsLoaded = true;
        } catch (_) {}
        loadingReviews = false;
        setSheet(() {});
      }

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => StatefulBuilder(
          builder: (sheetContext, setSheet) {
            Widget buildCommentList() {
              if (comments.items.isEmpty) {
                return const Center(
                  child: Text(
                    '暂无评论',
                    style: TextStyle(color: Color(0xFF999999), fontSize: 14),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                itemCount: comments.items.length,
                itemBuilder: (context, index) {
                  final comment = comments.items[index];
                  final avatar = widget.api.imageUrl(comment.avatar);
                  final timeText = _formatCommentTime(comment.time);
                  final liked = likedIds.contains(comment.id);
                  final count = likeCounts[comment.id] ?? comment.likes;
                  final likeText = count > 0 ? '$count' : '点赞';
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipOval(
                          child: avatar.isNotEmpty
                              ? Image.network(
                                  avatar,
                                  width: 38,
                                  height: 38,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 38,
                                    height: 38,
                                    color: const Color(0xFFEDEDED),
                                    child: const Icon(
                                      Icons.person,
                                      color: Color(0xFFBDBDBD),
                                      size: 20,
                                    ),
                                  ),
                                )
                              : Container(
                                  width: 38,
                                  height: 38,
                                  color: const Color(0xFFEDEDED),
                                  child: const Icon(
                                    Icons.person,
                                    color: Color(0xFFBDBDBD),
                                    size: 20,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                comment.name.isNotEmpty ? comment.name : '匿名用户',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF999999),
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                comment.content,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: Color(0xFF111111),
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  if (timeText.isNotEmpty)
                                    Text(
                                      timeText,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF999999),
                                      ),
                                    ),
                                  if (timeText.isNotEmpty)
                                    const SizedBox(width: 10),
                                  const Text(
                                    '回复',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF999999),
                                    ),
                                  ),
                                  const Spacer(),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () async {
                                      if (likedIds.contains(comment.id)) return;
                                      setSheet(() {
                                        likedIds.add(comment.id);
                                        likeCounts[comment.id] =
                                            (likeCounts[comment.id] ??
                                                comment.likes) +
                                            1;
                                      });
                                      try {
                                        await widget.api.likeComment(
                                          comment.id,
                                        );
                                      } catch (_) {
                                        if (sheetContext.mounted)
                                          setSheet(() {
                                            likedIds.remove(comment.id);
                                            likeCounts[comment.id] =
                                                ((likeCounts[comment.id] ??
                                                            (comment.likes +
                                                                1)) -
                                                        1)
                                                    .clamp(0, 1 << 30);
                                          });
                                      }
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          liked
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          size: 18,
                                          color: liked
                                              ? const Color(0xFFFF4D6A)
                                              : const Color(0xFF999999),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          likeText,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: liked
                                                ? const Color(0xFFFF4D6A)
                                                : const Color(0xFF999999),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            }

            Widget buildReviewList() {
              if (loadingReviews && reviewItems.isEmpty) {
                return const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                );
              }
              if (reviewItems.isEmpty) {
                return const Center(
                  child: Text(
                    '暂无剧评，快来写下第一条吧',
                    style: TextStyle(color: Color(0xFF999999), fontSize: 14),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                itemCount: reviewItems.length,
                itemBuilder: (context, index) {
                  final item = reviewItems[index];
                  final reviewId =
                      int.tryParse('${item['review_id'] ?? 0}') ?? 0;
                  final name =
                      (item['user_name'] ??
                              item['comment_name'] ??
                              item['user_nick_name'] ??
                              item['nickname'] ??
                              '匿名用户')
                          .toString()
                          .trim();
                  final content = (item['content'] ?? '').toString();
                  final time = _formatCommentTime(
                    int.tryParse('${item['create_time'] ?? 0}') ?? 0,
                  );
                  final score = int.tryParse('${item['score'] ?? 0}') ?? 0;
                  final up =
                      int.tryParse(
                        '${item['up_count'] ?? item['comment_up'] ?? 0}',
                      ) ??
                      0;
                  final liked =
                      likedReviewIds.contains(reviewId) ||
                      item['liked'] == true;
                  final avatar = widget.api.imageUrl(
                    (item['user_portrait'] ??
                            item['avatar'] ??
                            item['user_avatar'] ??
                            '')
                        .toString(),
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipOval(
                          child: avatar.isNotEmpty
                              ? Image.network(
                                  avatar,
                                  width: 38,
                                  height: 38,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 38,
                                    height: 38,
                                    color: const Color(0xFFEDEDED),
                                    child: const Icon(
                                      Icons.person,
                                      color: Color(0xFFBDBDBD),
                                      size: 20,
                                    ),
                                  ),
                                )
                              : Container(
                                  width: 38,
                                  height: 38,
                                  color: const Color(0xFFEDEDED),
                                  child: const Icon(
                                    Icons.person,
                                    color: Color(0xFFBDBDBD),
                                    size: 20,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      name.isEmpty ? '匿名用户' : name,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF999999),
                                        height: 1.2,
                                      ),
                                    ),
                                  ),
                                  if (score > 0)
                                    Text(
                                      '${score}分',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFFFFA726),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                content,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: Color(0xFF111111),
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  if (time.isNotEmpty)
                                    Text(
                                      time,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF999999),
                                      ),
                                    ),
                                  const Spacer(),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () async {
                                      if (reviewId <= 0 ||
                                          likedReviewIds.contains(reviewId))
                                        return;
                                      setSheet(() {
                                        likedReviewIds.add(reviewId);
                                        item['up_count'] = up + 1;
                                        item['liked'] = true;
                                      });
                                      try {
                                        await widget.api.likeReview(
                                          reviewId: reviewId,
                                          like: true,
                                        );
                                      } catch (_) {
                                        if (sheetContext.mounted)
                                          setSheet(() {
                                            likedReviewIds.remove(reviewId);
                                            item['up_count'] = up;
                                            item['liked'] = false;
                                          });
                                      }
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          liked
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          size: 18,
                                          color: liked
                                              ? const Color(0xFFFF4D6A)
                                              : const Color(0xFF999999),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          (int.tryParse(
                                                        '${item['up_count'] ?? up}',
                                                      ) ??
                                                      up) >
                                                  0
                                              ? '${int.tryParse('${item['up_count'] ?? up}') ?? up}'
                                              : '点赞',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: liked
                                                ? const Color(0xFFFF4D6A)
                                                : const Color(0xFF999999),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            }

            return Container(
              height: MediaQuery.of(sheetContext).size.height * 0.68,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: 52,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          left: 8,
                          child: IconButton(
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: Color(0xFF111111),
                              size: 26,
                            ),
                            onPressed: () => Navigator.of(sheetContext).pop(),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () => setSheet(() => tabIndex = 0),
                              child: Text(
                                '评论 ${comments.total}',
                                style: TextStyle(
                                  fontSize: 17,
                                  color: tabIndex == 0
                                      ? const Color(0xFF111111)
                                      : const Color(0xFF999999),
                                  fontWeight: tabIndex == 0
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            const SizedBox(width: 24),
                            GestureDetector(
                              onTap: () {
                                setSheet(() => tabIndex = 1);
                                loadReviews(setSheet);
                              },
                              child: Text(
                                '剧评 ${reviewTotal > 0 ? reviewTotal : ''}'
                                    .trim(),
                                style: TextStyle(
                                  fontSize: 17,
                                  color: tabIndex == 1
                                      ? const Color(0xFF111111)
                                      : const Color(0xFF999999),
                                  fontWeight: tabIndex == 1
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: tabIndex == 0
                        ? buildCommentList()
                        : buildReviewList(),
                  ),
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      14,
                      10,
                      14,
                      10 + MediaQuery.of(sheetContext).padding.bottom,
                    ),
                    decoration: const BoxDecoration(color: Colors.white),
                    child: Row(
                      children: [
                        if (tabIndex == 1)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onTap: () async {
                                final v = await showModalBottomSheet<double>(
                                  context: sheetContext,
                                  backgroundColor: Colors.white,
                                  shape: const RoundedRectangleBorder(
                                    borderRadius: BorderRadius.vertical(
                                      top: Radius.circular(16),
                                    ),
                                  ),
                                  builder: (ctx) => SafeArea(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const SizedBox(height: 12),
                                        const Text(
                                          '选择评分',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        for (final s0 in [
                                          10.0,
                                          8.0,
                                          6.0,
                                          4.0,
                                          2.0,
                                        ])
                                          ListTile(
                                            title: Text('${s0.toInt()} 分'),
                                            onTap: () => Navigator.pop(ctx, s0),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                                if (v != null) setSheet(() => reviewScore = v);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF7E6),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  reviewScore == null
                                      ? '评分'
                                      : '${reviewScore!.toInt()}分',
                                  style: const TextStyle(
                                    color: Color(0xFFFFA726),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4F5F7),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            alignment: Alignment.centerLeft,
                            child: TextField(
                              controller: tabIndex == 0
                                  ? _commentController
                                  : reviewController,
                              style: const TextStyle(
                                color: Color(0xFF111111),
                                fontSize: 15,
                              ),
                              decoration: InputDecoration(
                                hintText: tabIndex == 0
                                    ? '有趣评论千千万，不如你也来一条？'
                                    : '写下你的剧评...',
                                hintStyle: const TextStyle(
                                  color: Color(0xFF9A9FA8),
                                  fontSize: 15,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: () async {
                            if (tabIndex == 0) {
                              final text = _commentController.text.trim();
                              if (text.isEmpty) return;
                              try {
                                await widget.api.addComment(
                                  widget.detail.item.id,
                                  text,
                                  mid: AppConfig.dramaMid,
                                );
                                _commentController.clear();
                                if (mounted) showGlassMessage(context, '评论已提交');
                              } catch (e) {
                                if (mounted)
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('评论失败：$e')),
                                  );
                              }
                            } else {
                              final text = reviewController.text.trim();
                              if (text.isEmpty) return;
                              if (reviewScore == null) {
                                if (mounted)
                                  showGlassMessage(context, '请先选择评分');
                                return;
                              }
                              try {
                                await widget.api.submitScoreResult(
                                  vodId: widget.detail.item.id,
                                  score: reviewScore!,
                                  content: text,
                                  mid: AppConfig.dramaMid,
                                );
                                reviewController.clear();
                                reviewScore = null;
                                reviewsLoaded = false;
                                await loadReviews(setSheet);
                                if (mounted) showGlassMessage(context, '剧评已提交');
                              } catch (e) {
                                if (mounted)
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('剧评失败：$e')),
                                  );
                              }
                            }
                          },
                          child: const Icon(
                            Icons.send_rounded,
                            color: Color(0xFF111111),
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
      reviewController.dispose();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('加载评论失败：$e')));
      }
    }
  }

  Future<void> _downloadCurrent() async {
    if (!Session.instance.isLoggedIn) {
      if (!mounted) return;
      LoginPage.open(context);
      return;
    }
    final sources = widget.detail.playSources;
    if (sources.isEmpty) return;
    final source = sources[widget.sourceIndex.clamp(0, sources.length - 1)];
    if (widget.episodeIndex < 0 ||
        widget.episodeIndex >= source.episodes.length)
      return;
    final ep = source.episodes[widget.episodeIndex];
    try {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('开始解析下载地址...'),
            duration: Duration(seconds: 1),
          ),
        );
      final resolvedPlay = await _resolveDramaPlayUrl(
        context,
        api: widget.api,
        rawUrl: ep.url,
        source: source,
      );
      final resolvedUrl = resolvedPlay.url.trim();
      if (resolvedUrl.isEmpty) throw Exception('无法获取下载地址');
      DownloadManager().addAndStartTask(
        vodId: widget.detail.item.id.toString(),
        vodName: widget.detail.item.name,
        vodPic: widget.detail.item.pic,
        url: resolvedUrl,
        referer:
            resolvedPlay.headers['Referer'] ??
            resolvedPlay.headers['referer'] ??
            source.referer,
        episode: ep.name.isNotEmpty ? ep.name : '第${widget.episodeIndex + 1}集',
        forceFormat:
            resolvedUrl.toLowerCase().split('?').first.endsWith('.m3u8')
            ? 'hls'
            : 'mp4',
        mid: AppConfig.dramaMid,
        contentType: 'drama',
      );
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已加入下载队列')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('下载失败：$e')));
    }
  }

  void _shareCurrent() {
    final name = widget.detail.item.name;
    final ep = widget.episodeIndex + 1;
    Share.share(
      '$name 第$ep集 ${widget.api.baseUrl}/v1/drama/detail?vod_id=${widget.detail.item.id}',
    );
  }

  Widget _action(
    IconData icon,
    Color color,
    String label,
    VoidCallback onTap,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 11),
          ),
        ],
      ),
    ),
  );

  Future<void> _setSpeed(double speed) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      await controller.setPlaybackSpeed(speed);
    } catch (_) {}
  }

  bool _memberAllowed() {
    if (!AdsConfig.memberMode) return true;
    if (!Session.instance.isLoggedIn) return false;
    final u = Session.instance.user;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if ((u?.endTime ?? 0) > now) return true;
    if ((u?.groupId ?? 0) > 1) return true;
    return false;
  }

  Future<void> _fetchDanmaku() async {
    try {
      final raw = await widget.api.fetchDanmaku(
        widget.detail.item.id,
        episodeIndex: widget.episodeIndex,
        mid: AppConfig.dramaMid,
      );
      final items = <Map<String, dynamic>>[];
      for (final item in raw) {
        final text = (item['content'] ?? item['text'] ?? '').toString();
        if (text.trim().isEmpty) continue;
        final t = item['time'];
        final sec = t is num
            ? t.toInt()
            : int.tryParse(t?.toString() ?? '') ?? 0;
        items.add({
          'time': sec,
          'text': text,
          'color': _parseDanmakuColor(item['color']?.toString()),
          'type': _parseDanmakuType(item['mode'], item['position']),
          'sent': false,
        });
      }
      if (!mounted) return;
      setState(() {
        _danmakuItems = items;
        _lastDanmakuSecond = -1;
      });
    } catch (_) {
      if (!mounted) return;
      _danmakuItems = const [];
    }
  }

  void _emitDanmakuForSecond(int sec) {
    if (!_danmaku || !widget.danmakuOn) return;
    final dc = _danmakuController;
    if (dc == null || sec == _lastDanmakuSecond) return;
    _lastDanmakuSecond = sec;
    for (final item in _danmakuItems) {
      if (item['sent'] == true) continue;
      final t = item['time'] as int? ?? 0;
      if (t != sec) continue;
      item['sent'] = true;
      final text = (item['text'] ?? '').toString();
      if (text.isEmpty) continue;
      try {
        dc.addDanmaku(
          DanmakuContentItem(
            text,
            color: (item['color'] as Color?) ?? Colors.white,
            type: (item['type'] as DanmakuItemType?) ?? DanmakuItemType.scroll,
          ),
        );
      } catch (_) {}
    }
  }

  Future<void> _sync() async {
    if (!_memberAllowed()) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = Session.instance.isLoggedIn
              ? '会员模式已开启，请先开通会员或观看广告获取会员'
              : '会员模式已开启，请先登录后观看';
        });
      }
      return;
    }
    final generation = ++_playGeneration;
    final old = _controller;
    _controller = null;
    _isPlaying = false;
    _danmakuItems = const [];
    _lastDanmakuSecond = -1;
    _danmakuController?.clear();
    _danmakuController?.pause();
    if (old != null) {
      _saveWatchProgress(old);
      await old.disposeSafely();
    }
    if (!widget.isActive || !mounted) return;
    final sources = widget.detail.playSources;
    if (sources.isEmpty) return;
    final source = sources[widget.sourceIndex.clamp(0, sources.length - 1)];
    if (widget.episodeIndex < 0 ||
        widget.episodeIndex >= source.episodes.length)
      return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resolvedPlay = await _resolveDramaPlayUrl(
        context,
        api: widget.api,
        rawUrl: source.episodes[widget.episodeIndex].url,
        source: source,
      );
      final resolvedUrl = resolvedPlay.url.trim();
      if (!mounted || generation != _playGeneration) return;
      if (!isValidPlayUrl(resolvedUrl)) {
        setState(() {
          _loading = false;
          _error = '播放失败';
        });
        return;
      }
      var seekTo = widget.initialPositionSeconds;
      if (seekTo <= 0) {
        for (final h in legacy_user.UserStore().watchHistory) {
          if (h.mid == 13 &&
              h.videoId == widget.detail.item.id.toString() &&
              h.episodeIndex == widget.episodeIndex) {
            if (h.positionSeconds > 0) seekTo = h.positionSeconds;
            break;
          }
        }
      }
      final controller = VlcVideoController();
      try {
        await controller.open(
          resolvedUrl,
          headers: {
            'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36',
            if (source.referer.isNotEmpty) 'Referer': source.referer,
            ...resolvedPlay.headers,
          },
          play: false,
          start: seekTo > 3 ? Duration(seconds: seekTo) : null,
        );
      } catch (_) {
        await controller.disposeSafely();
        rethrow;
      }
      if (!mounted || generation != _playGeneration) {
        await controller.disposeSafely();
        return;
      }
      controller.addListener(() => _onChanged(controller));
      setState(() {
        _controller = controller;
        _loading = false;
        _isPlaying = false;
        _userPaused = false;
      });
      _fetchDanmaku();
      if (mounted &&
          generation == _playGeneration &&
          widget.isActive &&
          !_userPaused) {
        try {
          await controller.play();
        } catch (_) {}
      }
      await controller.setPlaybackSpeed(_speed.currentSpeed);
      if (seekTo > 0) {
        await controller.seekTo(Duration(seconds: seekTo));
        // play 前 seek 在部分内核无效，补一次，并多次重试兜底
        try {
          await controller.play();
        } catch (_) {}
        await controller.seekTo(Duration(seconds: seekTo));
        unawaited(() async {
          for (final delayMs in const [400, 1200, 2500, 4500]) {
            await Future<void>.delayed(Duration(milliseconds: delayMs));
            if (!mounted || generation != _playGeneration) return;
            final c = _controller;
            if (c == null || !c.value.isInitialized) return;
            final pos = c.value.position.inSeconds;
            if (pos >= (seekTo - 3)) {
              debugPrint(
                '[Resume][drama-detail:${widget.detail.item.id}] ok delay=${delayMs}ms target=${seekTo}s current=${pos}s',
              );
              return;
            }
            if (pos < 10 || pos < (seekTo - 10)) {
              debugPrint(
                '[Resume][drama-detail:${widget.detail.item.id}] retry delay=${delayMs}ms target=${seekTo}s current=${pos}s',
              );
              try {
                await c.seekTo(Duration(seconds: seekTo));
              } catch (_) {}
            }
          }
        }());
      }
      if (seekTo > 0) {
        unawaited(
          legacy_user.UserStore().addWatchHistory(
            legacy_user.WatchHistoryItem(
              mid: 13,
              videoId: widget.detail.item.id.toString(),
              episodeIndex: widget.episodeIndex,
              positionSeconds: seekTo,
              playFrom: source.code,
              timestamp: DateTime.now(),
              videoTitle: widget.detail.item.name,
              videoCover: widget.detail.item.pic,
            ),
          ),
        );
      }
    } catch (e) {
      final failedController = _controller;
      _controller = null;
      _isPlaying = false;
      await failedController?.disposeSafely();
      if (!mounted || generation != _playGeneration) return;
      setState(() {
        _loading = false;
        _error = '播放失败';
      });
    }
  }

  void _saveWatchProgress([VlcVideoController? c]) {
    final controller = c ?? _controller;
    if (controller == null) return;
    final sources = widget.detail.playSources;
    if (sources.isEmpty) return;
    final source = sources[widget.sourceIndex.clamp(0, sources.length - 1)];
    final pos = controller.value.position.inSeconds;
    if (pos == _lastHistorySaveSecond) return;
    _lastHistorySaveSecond = pos;
    if (pos <= 2) return;
    unawaited(
      legacy_user.UserStore().addWatchHistory(
        legacy_user.WatchHistoryItem(
          mid: 13,
          videoId: widget.detail.item.id.toString(),
          episodeIndex: widget.episodeIndex,
          positionSeconds: pos,
          playFrom: source.code,
          timestamp: DateTime.now(),
          videoTitle: widget.detail.item.name,
          videoCover: widget.detail.item.pic,
        ),
      ),
    );
  }

  void _onChanged(VlcVideoController c) {
    if (!mounted || !identical(c, _controller)) return;
    if (c.value.hasError) {
      setState(() {
        _loading = false;
        _isPlaying = false;
        _error = '播放失败';
      });
      return;
    }
    final playing = c.value.isPlaying;
    final pos = c.value.position.inSeconds;
    if (playing != _isPlaying) {
      setState(() => _isPlaying = playing);
      if (playing && _danmaku && widget.danmakuOn) {
        _danmakuController?.resume();
      } else {
        _danmakuController?.pause();
      }
    }
    _emitDanmakuForSecond(pos);
    widget.onPositionChanged?.call(pos);
    if (pos - _lastHistorySaveSecond >= 5 || c.value.isCompleted) {
      _saveWatchProgress(c);
    }
    if (c.value.isCompleted) widget.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.detail.playSources.isEmpty
        ? 0
        : widget
              .detail
              .playSources[widget.sourceIndex.clamp(
                0,
                widget.detail.playSources.length - 1,
              )]
              .episodes
              .length;
    final title = widget.detail.item.name;
    final epName = widget.detail.playSources.isEmpty
        ? ''
        : widget
              .detail
              .playSources[widget.sourceIndex.clamp(
                0,
                widget.detail.playSources.length - 1,
              )]
              .episodes[widget.episodeIndex.clamp(0, total - 1)]
              .name;
    void showSpeedMenu() {
      final c = _controller;
      if (c == null || !c.value.isInitialized) return;
      final options = <double>[0.75, 1.0, 1.25, 1.5, 2.0, 3.0];
      double current = c.value.playbackSpeed;
      bool miniWindow = false;
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setSheet) {
              Widget buildSettingItem({
                required IconData icon,
                required String title,
                Widget? trailing,
                VoidCallback? onTap,
              }) {
                return ListTile(
                  onTap: onTap,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  leading: Icon(icon, color: Colors.black87, size: 24),
                  title: Text(
                    title,
                    style: const TextStyle(fontSize: 16, color: Colors.black87),
                  ),
                  trailing: trailing,
                );
              }

              return Container(
                decoration: const BoxDecoration(
                  color: Color(0xFFF7F8FA),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                padding: const EdgeInsets.only(top: 12, bottom: 32),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey[400],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.speed,
                                  color: Colors.black87,
                                  size: 22,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  '倍速',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: options.map((s) {
                                final selected = (s - current).abs() < 0.01;
                                return GestureDetector(
                                  onTap: () async {
                                    setSheet(() => current = s);
                                    await c.setPlaybackSpeed(s);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? Colors.white
                                          : const Color(0xFFF2F3F5),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: selected
                                            ? Colors.black87
                                            : Colors.transparent,
                                      ),
                                    ),
                                    child: Text(
                                      '$s',
                                      style: TextStyle(
                                        color: selected
                                            ? Colors.black
                                            : Colors.black54,
                                        fontWeight: selected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            buildSettingItem(
                              icon: Icons.fullscreen_exit,
                              title: '清屏播放',
                              onTap: () {
                                Navigator.pop(ctx);
                                showGlassMessage(context, '清屏模式请在播放页使用');
                              },
                            ),
                            const Divider(height: 1, indent: 50),
                            buildSettingItem(
                              icon: Icons.picture_in_picture_alt,
                              title: '小窗模式',
                              trailing: Switch(
                                value: miniWindow,
                                activeColor: Colors.white,
                                activeTrackColor: Colors.redAccent,
                                onChanged: (value) async {
                                  setSheet(() => miniWindow = value);
                                  Navigator.pop(ctx);
                                  if (value) {
                                    final ok =
                                        await MediaControlService.supportsPictureInPicture();
                                    if (!ok) {
                                      if (mounted)
                                        showGlassMessage(
                                          context,
                                          '当前设备不支持小窗播放',
                                        );
                                      return;
                                    }
                                    await MediaControlService.enterPictureInPicture(
                                      aspectRatio: c.value.aspectRatio,
                                    );
                                  }
                                },
                              ),
                            ),
                            const Divider(height: 1, indent: 50),
                            buildSettingItem(
                              icon: Icons.download_outlined,
                              title: '离线缓存',
                              trailing: const Icon(
                                Icons.arrow_forward_ios,
                                size: 16,
                                color: Colors.black26,
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DramaPlayerPage(
                                      detail: widget.detail,
                                      initialSourceIndex: widget.sourceIndex,
                                      initialEpisodeIndex: widget.episodeIndex,
                                    ),
                                  ),
                                );
                              },
                            ),
                            const Divider(height: 1, indent: 50),
                            buildSettingItem(
                              icon: Icons.cast,
                              title: '投屏',
                              trailing: const Icon(
                                Icons.arrow_forward_ios,
                                size: 16,
                                color: Colors.black26,
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DramaPlayerPage(
                                      detail: widget.detail,
                                      initialSourceIndex: widget.sourceIndex,
                                      initialEpisodeIndex: widget.episodeIndex,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
    }

    return GestureDetector(
      onLongPress: showSpeedMenu,
      onTap: () {
        final c = _controller;
        if (c == null || !c.value.isInitialized) {
          if (_loading) return;
          _sync();
          return;
        }
        if (c.value.isPlaying) {
          c.pause();
          setState(() => _userPaused = true);
        } else {
          c.play();
          setState(() => _userPaused = false);
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_controller != null && _controller!.value.isInitialized)
            Positioned.fill(
              child: _controller!.buildView(
                fit: _controller!.value.aspectRatio >= 1
                    ? BoxFit.contain
                    : BoxFit.cover,
                // 竖屏短剧不强制默认16:9比例，避免压扁；横屏按真实比例contain
                aspectRatio: _controller!.value.aspectRatio >= 1
                    ? _controller!.value.aspectRatio
                    : 0,
              ),
            )
          else
            CachedNetworkImage(
              imageUrl: widget.api.imageUrl(widget.detail.item.pic),
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => const ColoredBox(color: Colors.black),
            ),
          if (_danmaku && widget.danmakuOn)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: widget.danmakuOpacity.clamp(0.2, 1.0),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return DanmakuScreen(
                        createdController: (DanmakuController e) {
                          _danmakuController = e;
                        },
                        option: DanmakuOption(
                          fontSize: widget.danmakuFontSize,
                          duration: widget.danmakuDuration,
                          strokeWidth: widget.danmakuStrokeWidth,
                          lineHeight: widget.danmakuArea,
                        ),
                        size: constraints.biggest,
                      );
                    },
                  ),
                ),
              ),
            ),
          if (_controller == null || !_controller!.value.isInitialized)
            Center(
              child: _loading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.black45,
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(color: Colors.white70),
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 42,
                      ),
                    ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x66000000),
                  Colors.transparent,
                  Color(0xCC000000),
                ],
                stops: [0, .4, 1],
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: MediaQuery.sizeOf(context).width * .34,
            child: DramaSideSpeedGesture(speed: _speed),
          ),
          Positioned(
            right: 12,
            bottom: 28,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _action(
                  Icons.swap_horiz_rounded,
                  Colors.white,
                  '换源',
                  () => widget.onSwitchSource?.call(),
                ),
                _action(
                  Icons.star_rounded,
                  _favorite ? Colors.amber : Colors.white,
                  '收藏',
                  _toggleFavorite,
                ),
                _action(
                  Icons.chat_bubble_rounded,
                  Colors.white,
                  '评论',
                  _openComments,
                ),
                _action(
                  Icons.favorite_rounded,
                  _liked ? Colors.redAccent : Colors.white,
                  '点赞',
                  _toggleLike,
                ),
                _action(
                  Icons.download_rounded,
                  Colors.white,
                  '下载',
                  _downloadCurrent,
                ),
                _action(Icons.share_rounded, Colors.white, '分享', _shareCurrent),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 86,
            bottom: 60,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () => setState(() => _danmaku = !_danmaku),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      _danmaku
                          ? Icons.subtitles_rounded
                          : Icons.subtitles_off_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (epName.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      epName,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: GestureDetector(
              onTap: widget.onOpenEpisodes,
              child: Container(
                color: const Color(0xCC1A1A1A),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            color: Colors.white24,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '观看完整短剧·全$total集',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_controller != null &&
                        _controller!.value.duration.inMilliseconds > 0)
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 2,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 5,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 10,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                        child: Slider(
                          value: _controller!.value.position.inMilliseconds
                              .clamp(
                                0,
                                _controller!.value.duration.inMilliseconds,
                              )
                              .toDouble(),
                          min: 0,
                          max: _controller!.value.duration.inMilliseconds
                              .toDouble(),
                          activeColor: Colors.white,
                          inactiveColor: Colors.white24,
                          onChanged: (v) => _controller!.seekTo(
                            Duration(milliseconds: v.toInt()),
                          ),
                        ),
                      )
                    else
                      Container(height: 2, color: Colors.white24),
                  ],
                ),
              ),
            ),
          ),
          if (_loading)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (_error != null)
            const Positioned.fill(
              child: Center(
                child: Text('播放失败', style: TextStyle(color: Colors.white70)),
              ),
            ),
          if (_userPaused && !_loading && _error == null)
            const Center(
              child: Icon(
                Icons.play_circle_outline_rounded,
                color: Colors.white70,
                size: 68,
              ),
            ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 110,
            left: 0,
            right: 0,
            child: Center(child: DramaSpeedIndicator(speed: _speed)),
          ),
        ],
      ),
    );
  }
}

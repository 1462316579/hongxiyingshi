part of 'vedios.dart';

class _PlayingBars extends StatefulWidget {
  final Color color;
  final double size;
  const _PlayingBars({this.color = Colors.white, this.size = 14});

  @override
  State<_PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<_PlayingBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.size;
    final w = widget.size;
    final barW = (w - 4) / 3;
    return SizedBox(
      width: w,
      height: h,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          double v(double phase) {
            final t = (_c.value + phase) % 1.0;
            final wave = t < 0.5 ? (t * 2) : (2 - t * 2); // 0..1..0
            return 0.25 + 0.75 * wave;
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _bar(barW, h * v(0.0)),
              const SizedBox(width: 2),
              _bar(barW, h * v(0.33)),
              const SizedBox(width: 2),
              _bar(barW, h * v(0.66)),
            ],
          );
        },
      ),
    );
  }

  Widget _bar(double width, double height) {
    return Container(
      width: width,
      height: height.clamp(2.0, widget.size),
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: BorderRadius.circular(1),
      ),
    );
  }
}

class IntroPageResult {
  final int? sourceIndex;
  final int? episodeIndex;
  const IntroPageResult({this.sourceIndex, this.episodeIndex});
}

class VideoBlurbDetailPage extends StatefulWidget {
  final String title;
  final String blurb;
  final List<String> playFromList;
  final List<List<Map<String, String>>> playUrlsList;
  final int currentPlayFromIndex;
  final int currentEpisodeIndex;
  final int? vodId;
  final int? typeId;

  const VideoBlurbDetailPage({
    super.key,
    required this.title,
    required this.blurb,
    this.playFromList = const [],
    this.playUrlsList = const [],
    this.currentPlayFromIndex = 0,
    this.currentEpisodeIndex = 0,
    this.vodId,
    this.typeId,
  });

  @override
  State<VideoBlurbDetailPage> createState() => _VideoBlurbDetailPageState();
}

class _VideoBlurbDetailPageState extends State<VideoBlurbDetailPage> {
  late int _sourceIndex;
  late int _episodeIndex;

  @override
  void initState() {
    super.initState();
    _sourceIndex = widget.currentPlayFromIndex;
    _episodeIndex = widget.currentEpisodeIndex;
  }

  void _popResult() {
    Navigator.of(context).pop(
      IntroPageResult(sourceIndex: _sourceIndex, episodeIndex: _episodeIndex),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1A1C24) : const Color(0xFFF8F9FC);
    final card = isDark ? const Color(0xFF232634) : Colors.white;
    final fg = isDark ? Colors.white : const Color(0xFF1E2430);
    final sub = isDark ? Colors.white70 : const Color(0xFF666666);
    final episodes =
        (_sourceIndex >= 0 && _sourceIndex < widget.playUrlsList.length)
        ? widget.playUrlsList[_sourceIndex]
        : const <Map<String, String>>[];

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(AppIcons.back, color: fg, size: 22),
          onPressed: _popResult,
        ),
        title: Text(
          '简介',
          style: TextStyle(
            color: fg,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title.isEmpty ? '视频详情' : widget.title,
                    style: TextStyle(
                      color: fg,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _popResult,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('返回详情'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => setState(() {}),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('刷新'),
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
                color: card,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '播放源',
                    style: TextStyle(
                      color: fg,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (widget.playFromList.isEmpty)
                    Text('暂无播放源', style: TextStyle(color: sub))
                  else
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: List.generate(widget.playFromList.length, (i) {
                        final selected = i == _sourceIndex;
                        return ChoiceChip(
                          label: Text(widget.playFromList[i]),
                          selected: selected,
                          onSelected: (_) {
                            setState(() {
                              _sourceIndex = i;
                              _episodeIndex = 0;
                            });
                          },
                        );
                      }),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '选集',
                    style: TextStyle(
                      color: fg,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (episodes.isEmpty)
                    Text('暂无选集', style: TextStyle(color: sub))
                  else
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: List.generate(episodes.length, (i) {
                        final selected = i == _episodeIndex;
                        final name = (episodes[i]['name'] ?? '第${i + 1}集')
                            .toString();
                        return ChoiceChip(
                          label: Text(name),
                          selected: selected,
                          onSelected: (_) => setState(() => _episodeIndex = i),
                        );
                      }),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '相关推荐',
                    style: TextStyle(
                      color: fg,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  VideoStreaming(
                    currentVideoId: widget.vodId,
                    typeId: widget.typeId,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayingWaveIcon extends StatefulWidget {
  final Color color;
  final double size;

  const _PlayingWaveIcon({required this.color, this.size = 14});

  @override
  State<_PlayingWaveIcon> createState() => _PlayingWaveIconState();
}

class _PlayingWaveIconState extends State<_PlayingWaveIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size + 6,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _bar(0.0),
              const SizedBox(width: 2),
              _bar(0.28),
              const SizedBox(width: 2),
              _bar(0.56),
            ],
          );
        },
      ),
    );
  }

  Widget _bar(double phase) {
    final v =
        (math.sin((_controller.value * 2 * math.pi) + (phase * 2 * math.pi)) +
            1) /
        2;
    final minH = widget.size * 0.28;
    final h = minH + (v * (widget.size - minH));
    return Container(
      width: 3,
      height: h,
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: BorderRadius.circular(1.5),
      ),
    );
  }
}

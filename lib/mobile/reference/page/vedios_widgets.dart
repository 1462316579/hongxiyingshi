part of 'vedios.dart';

class VideoBlurbDetailPage extends StatelessWidget {
  final String title;
  final String blurb;

  const VideoBlurbDetailPage({
    super.key,
    required this.title,
    required this.blurb,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1A1C24) : const Color(0xFFF8F9FC);
    final fg = Theme.of(context).colorScheme.onSurface;
    final text = blurb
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
    final safeText = text.length > 8000 ? '${text.substring(0, 8000)}...' : (text.isEmpty ? '暂无简介' : text);
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(AppIcons.back, color: fg, size: 22),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('简介', style: TextStyle(color: fg, fontSize: 18, fontWeight: FontWeight.w600)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: SelectableText(
            safeText,
            style: TextStyle(color: fg, fontSize: 14, height: 1.7),
          ),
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

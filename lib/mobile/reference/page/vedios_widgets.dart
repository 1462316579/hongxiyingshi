part of 'vedios.dart';

class VideoBlurbDetailPage extends StatelessWidget {
  final String title;
  final String blurb;

  const VideoBlurbDetailPage({
    super.key,
    required this.title,
    required this.blurb,
  });
  //101
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF1A1C24)
          : const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1A1C24)
            : const Color(0xFFF8F9FC),
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            AppIcons.back,
            color: Theme.of(context).colorScheme.onSurface,
            size: 22,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          title,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 18,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16.0),
        child: Text(
          blurb,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 14,
            height: 1.5,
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

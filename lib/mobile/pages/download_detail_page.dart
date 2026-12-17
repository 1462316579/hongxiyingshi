import 'dart:io';

import 'package:flutter/material.dart';

import '../reference/page/models/vlc_video_controller.dart';

import '../core/download_service.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

class DownloadDetailPage extends StatelessWidget {
  final int vodId;
  final int mid;
  final String title;
  final String poster;
  const DownloadDetailPage({
    super.key,
    required this.vodId,
    required this.mid,
    required this.title,
    required this.poster,
  });

  @override
  Widget build(BuildContext context) {
    final service = DownloadService.instance;
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final tasks = service.tasks
            .where((t) => t.vodId == vodId && t.mid == mid)
            .toList();
        return GlassScaffold(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
                child: Row(
                  children: [
                    GlassIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      size: 40,
                      iconSize: 18,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: GlassPalette.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: tasks.isEmpty
                    ? const GlassEmpty(
                        message: '暂无下载记录',
                        icon: Icons.download_done_rounded,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
                        itemCount: tasks.length,
                        itemBuilder: (context, i) {
                          final t = tasks[i];
                          return GlassCard(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: GlassPalette.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        _statusText(t),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: _statusColor(t),
                                        ),
                                      ),
                                      if (t.status ==
                                          DownloadStatus.downloading) ...[
                                        const SizedBox(height: 8),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                          child: LinearProgressIndicator(
                                            value: t.progress,
                                            minHeight: 4,
                                            backgroundColor:
                                                GlassPalette.glassBorder,
                                            valueColor:
                                                const AlwaysStoppedAnimation(
                                                  GlassPalette.accentDeep,
                                                ),
                                          ),
                                        ),
                                      ],
                                      if (t.error != null &&
                                          t.error!.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 4,
                                          ),
                                          child: Text(
                                            t.error!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Colors.redAccent,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (t.status == DownloadStatus.downloading)
                                  GlassIconButton(
                                    icon: Icons.pause_rounded,
                                    size: 36,
                                    iconSize: 18,
                                    onTap: () => service.pause(t),
                                  )
                                else if (t.status == DownloadStatus.paused ||
                                    t.status == DownloadStatus.failed)
                                  GlassIconButton(
                                    icon: Icons.play_arrow_rounded,
                                    size: 36,
                                    iconSize: 18,
                                    onTap: () => service.start(t),
                                  )
                                else if (t.status == DownloadStatus.done)
                                  GlassIconButton(
                                    icon: Icons.play_circle_outline_rounded,
                                    size: 36,
                                    iconSize: 18,
                                    onTap: () => _openOffline(context, t),
                                  ),
                                const SizedBox(width: 4),
                                GlassIconButton(
                                  icon: Icons.delete_outline_rounded,
                                  size: 36,
                                  iconSize: 18,
                                  onTap: () => service.remove(t),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _statusText(DownloadTask t) {
    switch (t.status) {
      case DownloadStatus.downloading:
        final pct = (t.progress * 100).toStringAsFixed(0);
        return '下载中 $pct%';
      case DownloadStatus.paused:
        return '已暂停';
      case DownloadStatus.done:
        return '已完成 · 离线可看';
      case DownloadStatus.failed:
        return '失败';
      case DownloadStatus.pending:
        return '等待中';
    }
  }

  Color _statusColor(DownloadTask t) {
    switch (t.status) {
      case DownloadStatus.downloading:
        return GlassPalette.accentDeep;
      case DownloadStatus.done:
        return const Color(0xFF2E7D32);
      case DownloadStatus.failed:
        return Colors.redAccent;
      default:
        return GlassPalette.inkFaint;
    }
  }

  Future<void> _openOffline(BuildContext context, DownloadTask t) async {
    final path = t.savePath;
    if (path.isEmpty) return;
    final file = File(path);
    final dir = Directory(path);
    final exists = await file.exists() || await dir.exists();
    if (!exists) {
      if (context.mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('本地文件不存在')));
      return;
    }
    if (t.contentType == 'novel' || t.mid == 2) {
      // simple local novel view
      final text = await File(path).readAsString();
      if (!context.mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _LocalNovelPage(title: t.name, text: text),
        ),
      );
      return;
    }
    if (t.contentType == 'comic' || t.mid == 12) {
      final d = Directory(path);
      if (await d.exists()) {
        final images =
            d
                .listSync()
                .whereType<File>()
                .map((e) => e.path)
                .where(
                  (p) => RegExp(
                    r'\.(jpg|jpeg|png|webp|gif)$',
                    caseSensitive: false,
                  ).hasMatch(p),
                )
                .toList()
              ..sort();
        if (!context.mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => _LocalComicPage(title: t.name, images: images),
          ),
        );
        return;
      }
    }
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _LocalVideoPage(title: t.name, path: path),
      ),
    );
  }
}

class _LocalVideoPage extends StatefulWidget {
  final String title;
  final String path;
  const _LocalVideoPage({required this.title, required this.path});
  @override
  State<_LocalVideoPage> createState() => _LocalVideoPageState();
}

class _LocalVideoPageState extends State<_LocalVideoPage> {
  late final VlcVideoController _controller;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VlcVideoController();
    _controller.addListener(() {
      if (mounted) setState(() {});
    });
    _controller
        .initialize(url: Uri.file(widget.path).toString(), play: true)
        .then((_) {
          if (!mounted) return;
          setState(() => _ready = true);
        })
        .catchError((e) {
          if (!mounted) return;
          setState(() => _error = e.toString());
        });
  }

  @override
  void dispose() {
    _controller.disposeSafely();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _controller.value;
    final dur = value.duration.inMilliseconds;
    final pos = value.position.inMilliseconds.clamp(0, dur > 0 ? dur : 1);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Center(
        child: _error != null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '播放失败: $_error',
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
              )
            : !_ready && !value.isInitialized
            ? const CircularProgressIndicator(color: Colors.white)
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AspectRatio(
                    aspectRatio: value.aspectRatio == 0
                        ? 16 / 9
                        : value.aspectRatio,
                    child: _controller.buildView(),
                  ),
                  if (dur > 0)
                    Slider(
                      value: pos.toDouble(),
                      max: dur.toDouble(),
                      onChanged: (v) =>
                          _controller.seekTo(Duration(milliseconds: v.toInt())),
                    ),
                  IconButton(
                    icon: Icon(
                      value.isPlaying
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_filled,
                      color: Colors.white,
                      size: 48,
                    ),
                    onPressed: () {
                      if (value.isPlaying) {
                        _controller.pause();
                      } else {
                        _controller.play();
                      }
                    },
                  ),
                ],
              ),
      ),
    );
  }
}

class _LocalNovelPage extends StatelessWidget {
  final String title;
  final String text;
  const _LocalNovelPage({required this.title, required this.text});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: AuroraBackground(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SelectableText(
            text.isEmpty ? '(无内容)' : text,
            style: const TextStyle(fontSize: 16, height: 1.8),
          ),
        ),
      ),
    );
  }
}

class _LocalComicPage extends StatelessWidget {
  final String title;
  final List<String> images;
  const _LocalComicPage({required this.title, required this.images});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: AuroraBackground(
        child: images.isEmpty
            ? const Center(child: Text('无图片'))
            : ListView.builder(
                itemCount: images.length,
                itemBuilder: (context, i) => Image.file(
                  File(images[i]),
                  fit: BoxFit.fitWidth,
                  errorBuilder: (_, __, ___) => const SizedBox(
                    height: 100,
                    child: Center(child: Icon(Icons.broken_image)),
                  ),
                ),
              ),
      ),
    );
  }
}

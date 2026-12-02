import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/download_service.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

/// 下载管理页:列出所有任务、进度、暂停/恢复/删除。
class DownloadPage extends StatefulWidget {
  const DownloadPage({super.key});

  @override
  State<DownloadPage> createState() => _DownloadPageState();
}

class _DownloadPageState extends State<DownloadPage> {
  final _service = DownloadService.instance;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _service.ensureInitialized().then((_) {
      if (mounted) setState(() => _loading = false);
    });
    _service.addListener(_onUpdate);
  }

  @override
  void dispose() {
    _service.removeListener(_onUpdate);
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  String _formatBytes(int n) {
    if (n < 1024) return '${n}B';
    if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(1)}KB';
    if (n < 1024 * 1024 * 1024) {
      return '${(n / 1024 / 1024).toStringAsFixed(1)}MB';
    }
    return '${(n / 1024 / 1024 / 1024).toStringAsFixed(2)}GB';
  }

  @override
  Widget build(BuildContext context) {
    final tasks = _service.tasks;
    return GlassScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                const Expanded(
                  child: Text(
                    '下载管理',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: GlassPalette.ink,
                    ),
                  ),
                ),
                if (tasks.any((t) => t.status == DownloadStatus.done))
                  TextButton(
                    onPressed: () async {
                      await _service.clearCompleted();
                    },
                    child: const Text(
                      '清理已完成',
                      style: TextStyle(
                        fontSize: 12,
                        color: GlassPalette.inkSoft,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const GlassLoading()
                : tasks.isEmpty
                    ? const GlassEmpty(
                        message: '暂无下载任务',
                        icon: Icons.download_done_rounded,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
                        itemCount: tasks.length,
                        itemBuilder: (context, index) =>
                            _TaskTile(
                              task: tasks[index],
                              onPause: () =>
                                  _service.pause(tasks[index]),
                              onResume: () =>
                                  _service.start(tasks[index]),
                              onRemove: () =>
                                  _service.remove(tasks[index]),
                              formatBytes: _formatBytes,
                            ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({
    required this.task,
    required this.onPause,
    required this.onResume,
    required this.onRemove,
    required this.formatBytes,
  });

  final DownloadTask task;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onRemove;
  final String Function(int) formatBytes;

  @override
  Widget build(BuildContext context) {
    final isActive = task.status == DownloadStatus.downloading;
    final isDone = task.status == DownloadStatus.done;
    final isFailed = task.status == DownloadStatus.failed;
    final progress = task.progress;

    final statusLabel = switch (task.status) {
      DownloadStatus.pending => '等待中',
      DownloadStatus.downloading =>
        '${(progress * 100).toStringAsFixed(1)}%',
      DownloadStatus.paused => '已暂停',
      DownloadStatus.done => '已完成',
      DownloadStatus.failed => '失败',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LiquidGlass(
        radius: GlassPalette.radiusMd,
        blur: 14,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 56,
                height: 76,
                child: task.poster.isEmpty
                    ? const ColoredBox(
                        color: GlassPalette.glassFillStrong,
                        child: Icon(
                          Icons.movie_outlined,
                          color: GlassPalette.inkFaint,
                        ),
                      )
                    : CachedNetworkImage(
                        imageUrl:
                            MobileApi.instance.imageUrl(task.poster),
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => const ColoredBox(
                          color: GlassPalette.glassFillStrong,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: GlassPalette.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isFailed
                        ? (task.error ?? '下载失败')
                        : '${formatBytes(task.received)} / ${task.total > 0 ? formatBytes(task.total) : '?'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: isFailed
                          ? GlassPalette.pink
                          : GlassPalette.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: isDone ? 1 : (progress > 0 ? progress : null),
                      minHeight: 4,
                      backgroundColor:
                          Colors.white.withValues(alpha: 0.08),
                      valueColor: AlwaysStoppedAnimation(
                        isDone
                            ? GlassPalette.mint
                            : isFailed
                                ? GlassPalette.pink
                                : GlassPalette.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 10,
                      color: isDone
                          ? GlassPalette.mint
                          : isFailed
                              ? GlassPalette.pink
                              : GlassPalette.inkFaint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isActive)
                  GlassIconButton(
                    icon: Icons.pause_rounded,
                    size: 34,
                    iconSize: 18,
                    onTap: onPause,
                  )
                else if (!isDone)
                  GlassIconButton(
                    icon: Icons.play_arrow_rounded,
                    size: 34,
                    iconSize: 18,
                    onTap: onResume,
                  ),
                const SizedBox(height: 6),
                GlassIconButton(
                  icon: Icons.delete_outline_rounded,
                  size: 34,
                  iconSize: 18,
                  onTap: () async {
                    final ok = await showGlassSheet<bool>(
                      context,
                      builder: (ctx) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            '删除任务?',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: GlassPalette.ink,
                            ),
                          ),
                          const SizedBox(height: 18),
                          GradientButton(
                            label: '删除',
                            icon: Icons.delete_outline_rounded,
                            gradient: GlassPalette.warmGradient,
                            onTap: () => Navigator.of(ctx).pop(true),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) onRemove();
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

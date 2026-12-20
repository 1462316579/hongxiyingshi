import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/vlc_video_controller.dart';

import '../services/download_manager.dart';
import 'download_page.dart';

Future<String?> showDeleteDownloadSheet(
  BuildContext context, {
  int count = 1,
}) async {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) {
      String? mode; // 'list' | 'all'
      return StatefulBuilder(
        builder: (ctx, setSheet) {
          Widget option({
            required String value,
            required String title,
            String? warn,
          }) {
            final selected = mode == value;
            return InkWell(
              onTap: () => setSheet(() => mode = value),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFF1A1A1A)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFF1A1A1A)
                              : const Color(0xFFC9C9C9),
                          width: 1.5,
                        ),
                      ),
                      child: selected
                          ? const Icon(
                              Icons.check,
                              size: 14,
                              color: Colors.white,
                            )
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          color: Color(0xFF333333),
                          height: 1.3,
                        ),
                      ),
                    ),
                    if (warn != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF1F0),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          warn,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFE5483C),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          final canConfirm = mode != null;
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              24,
              20,
              20 + MediaQuery.of(ctx).padding.bottom,
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '删除下载记录',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    count > 1 ? '确认要删除选中的 $count 条下载记录吗？' : '确认要删除选中的下载记录吗？',
                    style: const TextStyle(
                      fontSize: 15,
                      color: Color(0xFF333333),
                    ),
                  ),
                  const SizedBox(height: 20),
                  option(value: 'list', title: '仅删除下载记录（保留本地文件）'),
                  const SizedBox(height: 2),
                  option(value: 'all', title: '同时删除本地文件', warn: '不可恢复'),
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: TextButton.styleFrom(
                              backgroundColor: const Color(0xFFF5F5F5),
                              foregroundColor: const Color(0xFF1A1A1A),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const Text('取消'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: TextButton(
                            onPressed: canConfirm
                                ? () => Navigator.of(ctx).pop(mode)
                                : null,
                            style: TextButton.styleFrom(
                              backgroundColor: canConfirm
                                  ? const Color(0xFFFFECE8)
                                  : const Color(0xFFF5F5F5),
                              foregroundColor: canConfirm
                                  ? const Color(0xFFE5483C)
                                  : const Color(0xFFBFBFBF),
                              disabledBackgroundColor: const Color(0xFFF5F5F5),
                              disabledForegroundColor: const Color(0xFFBFBFBF),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const Text('确定'),
                          ),
                        ),
                      ),
                    ],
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

Future<void> _confirmRemoveTask(BuildContext context, DownloadTask task) async {
  final action = await showDeleteDownloadSheet(context);
  if (action == 'list') {
    DownloadManager().removeTask(task, deleteFile: false);
  } else if (action == 'all') {
    DownloadManager().removeTask(task, deleteFile: true);
  }
}

class DownloadDetailPage extends StatelessWidget {
  final String vodId;
  final String vodName;
  final String vodPic;
  final int mid;

  /// true: 只显示下载中的章节；false: 只显示已缓存完成章节
  final bool downloadingOnly;
  const DownloadDetailPage({
    super.key,
    required this.vodId,
    required this.vodName,
    required this.vodPic,
    this.mid = 1,
    this.downloadingOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: DownloadManager(),
      builder: (context, _) {
        final allTasks = DownloadManager().tasks
            .where((t) => t.vodId == vodId && t.mid == mid)
            .toList();
        final downloading = allTasks
            .where(
              (t) =>
                  t.status == 'downloading' ||
                  t.status == 'paused' ||
                  t.status == 'waiting' ||
                  t.status == 'failed',
            )
            .toList();
        final completed = allTasks
            .where((t) => t.status == 'completed')
            .toList();
        final moduleLabel = allTasks.isEmpty
            ? '下载'
            : allTasks.first.moduleLabel;
        return Scaffold(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF14122B)
              : const Color(0xFFF6F7FB),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.black87),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Text(
              '$moduleLabel管理',
              style: const TextStyle(
                color: Colors.black87,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            centerTitle: true,
            actions: [
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.black54),
                onPressed: () {
                  for (var t in List<DownloadTask>.from(allTasks)) {
                    DownloadManager().removeTask(t);
                  }
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CachedNetworkImage(
                        imageUrl: vodPic,
                        width: 72,
                        height: 96,
                        fit: BoxFit.cover,
                        placeholder: (context, url) =>
                            Container(color: Colors.grey[200]),
                        errorWidget: (context, url, error) => Container(
                          color: Colors.grey[200],
                          child: const Icon(Icons.broken_image, size: 36),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            vodName,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: Colors.black87,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '已完成 ${completed.length} · 下载中 ${downloading.length}',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (downloadingOnly) ...[
                _sectionTitle('下载中'),
                _taskCard(
                  children: downloading.isEmpty
                      ? [_emptyTip('暂无下载中的内容')]
                      : downloading
                            .map((task) => _buildDownloadingItem(context, task))
                            .toList(),
                ),
              ] else ...[
                _sectionTitle('已完成'),
                _taskCard(
                  children: completed.isEmpty
                      ? [_emptyTip('暂无已完成的内容')]
                      : completed
                            .map((task) => _buildCompletedItem(context, task))
                            .toList(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: Colors.black87,
      ),
    ),
  );

  Widget _taskCard({required List<Widget> children}) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(children: children),
  );

  Widget _emptyTip(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Center(
      child: Text(
        text,
        style: TextStyle(color: Colors.grey[500], fontSize: 14),
      ),
    ),
  );

  Widget _buildDownloadingItem(BuildContext context, DownloadTask task) {
    final pct = (task.progress * 100).toStringAsFixed(0);
    final statusText = task.status == 'failed'
        ? '失败'
        : task.status == 'waiting'
        ? '等待中'
        : task.status == 'paused'
        ? '已暂停 $pct%'
        : '$pct%';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.episode,
                      style: const TextStyle(
                        fontSize: 15,
                        color: Colors.black87,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: task.progress,
                      minHeight: 5,
                      backgroundColor: Colors.grey[200],
                      color: task.status == 'failed' ? Colors.red : Colors.blue,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 12,
                        color: task.status == 'failed'
                            ? Colors.red
                            : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  task.status == 'paused'
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                ),
                onPressed: () {
                  if (task.status == 'paused') {
                    DownloadManager().resumeTask(task);
                  } else {
                    DownloadManager().pauseTask(task);
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.redAccent),
                onPressed: () => _confirmRemoveTask(context, task),
              ),
            ],
          ),
        ),
        Divider(color: Colors.grey[100], height: 1),
      ],
    );
  }

  Widget _buildCompletedItem(BuildContext context, DownloadTask task) {
    return Column(
      children: [
        InkWell(
          onTap: () => _openTask(context, task),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${task.moduleLabel} · ${task.episode}',
                    style: const TextStyle(fontSize: 15, color: Colors.black87),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  task.contentType == 'comic'
                      ? Icons.folder_open_rounded
                      : Icons.play_circle_fill_rounded,
                  color: Colors.blue,
                ),
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                  ),
                  onPressed: () => _confirmRemoveTask(context, task),
                ),
              ],
            ),
          ),
        ),
        Divider(color: Colors.grey[100], height: 1),
      ],
    );
  }

  Future<void> _openTask(BuildContext context, DownloadTask task) async {
    if (task.savePath.isEmpty) return;
    final path = task.savePath;
    if (task.contentType == 'novel' || task.mid == 2) {
      final f = File(path);
      if (await f.exists()) {
        final text = await f.readAsString();
        if (context.mounted)
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => _LocalNovelPage(title: task.episode, text: text),
            ),
          );
      }
      return;
    }
    if (task.contentType == 'comic' || task.mid == 12) {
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
        if (context.mounted)
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  _LocalComicPage(title: task.episode, images: images),
            ),
          );
      }
      return;
    }
    final f = File(path);
    if (!await f.exists()) {
      if (context.mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('本地文件不存在')));
      return;
    }
    if (context.mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _LocalVideoPage(title: task.episode, path: path),
        ),
      );
    }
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
  bool _showControls = true;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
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
        .catchError((_) {
          if (!mounted) return;
          setState(() => _error = '播放失败');
        });
  }

  @override
  void dispose() {
    _controller.disposeSafely();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  String _fmt(Duration d) {
    final total = d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final v = _controller.value;
    final dur = v.duration;
    final pos = v.position > dur ? dur : v.position;
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showControls = !_showControls),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: _error != null
                  ? const Text('播放失败', style: TextStyle(color: Colors.white70))
                  : !_ready
                  ? const CircularProgressIndicator(color: Colors.white)
                  : AspectRatio(
                      aspectRatio: v.aspectRatio == 0 ? 16 / 9 : v.aspectRatio,
                      child: _controller.buildView(),
                    ),
            ),
            if (_showControls)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Text(
                          widget.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_showControls && _ready && _error == null)
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (dur.inMilliseconds > 0)
                        Slider(
                          value: pos.inMilliseconds
                              .clamp(0, dur.inMilliseconds)
                              .toDouble(),
                          max: dur.inMilliseconds.toDouble(),
                          onChanged: (x) => _controller.seekTo(
                            Duration(milliseconds: x.toInt()),
                          ),
                        ),
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(
                              v.isPlaying
                                  ? Icons.pause_circle_filled
                                  : Icons.play_circle_filled,
                              color: Colors.white,
                              size: 42,
                            ),
                            onPressed: () => v.isPlaying
                                ? _controller.pause()
                                : _controller.play(),
                          ),
                          Text(
                            _fmt(pos),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                          const Text(
                            ' / ',
                            style: TextStyle(
                              color: Colors.white38,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            _fmt(dur),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class DownloadingTasksPage extends StatelessWidget {
  const DownloadingTasksPage({super.key});

  String _formatSpeed(double speed) {
    if (speed < 1024) return '${speed.toStringAsFixed(0)} B/s';
    if (speed < 1024 * 1024) return '${(speed / 1024).toStringAsFixed(1)} KB/s';
    return '${(speed / 1024 / 1024).toStringAsFixed(2)} MB/s';
  }

  String _formatFileSize(int size) {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    if (size < 1024 * 1024 * 1024) {
      return '${(size / 1024 / 1024).toStringAsFixed(2)} MB';
    }
    return '${(size / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: DownloadManager(),
      builder: (context, _) {
        final tasks = DownloadManager().tasks
            .where(
              (t) =>
                  t.status == 'downloading' ||
                  t.status == 'paused' ||
                  t.status == 'waiting' ||
                  t.status == 'failed',
            )
            .toList();
        return Scaffold(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF14122B)
              : const Color(0xFFF6F7FB),
          appBar: AppBar(title: const Text('正在下载'), centerTitle: true),
          body: tasks.isEmpty
              ? const Center(child: Text('暂无正在下载的任务'))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  itemCount: tasks.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final task = tasks[index];
                    final pct = (task.progress * 100)
                        .clamp(0, 100)
                        .toStringAsFixed(0);
                    final speed = task.getSmoothSpeed() > 0
                        ? _formatSpeed(task.getSmoothSpeed())
                        : '--';
                    final baseSize =
                        (task.isDirectoryBundle || task.totalFileSize == 0)
                        ? _formatFileSize(task.fileSize)
                        : '${_formatFileSize(task.fileSize)}/${_formatFileSize(task.totalFileSize)}';
                    final size = (task.isM3U8 && task.totalSegments > 0)
                        ? '$baseSize  分片 ${task.completedSegments}/${task.totalSegments}'
                        : baseSize;
                    final statusText = switch (task.status) {
                      'failed' => '失败',
                      'paused' => '已暂停',
                      'waiting' => '等待中',
                      _ => '下载中',
                    };
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: CachedNetworkImage(
                              imageUrl: task.vodPic,
                              width: 64,
                              height: 90,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => Container(
                                width: 64,
                                height: 90,
                                color: Colors.grey[200],
                                child: const Icon(Icons.broken_image),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  task.vodName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black87,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  task.episode,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey[700],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                LinearProgressIndicator(
                                  value: task.progress,
                                  minHeight: 6,
                                  backgroundColor: Colors.grey[200],
                                  color: task.status == 'failed'
                                      ? Colors.red
                                      : Colors.blue,
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Text(
                                      '$statusText $pct%',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: task.status == 'failed'
                                            ? Colors.red
                                            : Colors.grey[700],
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      speed,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey[700],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  size,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                  ),
                                ),
                                if (task.status == 'failed' &&
                                    task.error.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      task.error,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.red,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(
                                  task.status == 'paused'
                                      ? Icons.play_arrow
                                      : Icons.pause,
                                ),
                                onPressed: () {
                                  if (task.status == 'paused' ||
                                      task.status == 'failed') {
                                    DownloadManager().resumeTask(task);
                                  } else {
                                    DownloadManager().pauseTask(task);
                                  }
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () =>
                                    DownloadManager().removeTask(task),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        );
      },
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
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF14122B)
          : const Color(0xFFF6F7FB),
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SelectableText(
          text.isEmpty ? '(无内容)' : text,
          style: const TextStyle(fontSize: 16, height: 1.8),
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
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF14122B)
          : const Color(0xFFF6F7FB),
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: images.isEmpty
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
    );
  }
}

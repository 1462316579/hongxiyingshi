import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/download_service.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';
import 'download_detail_page.dart';

/// 下载管理页:按作品分组，点击进入详情。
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

  @override
  Widget build(BuildContext context) {
    final tasks = _service.tasks;
    final groups = <String, List<DownloadTask>>{};
    for (final t in tasks) {
      final key = '${t.mid}_${t.vodId}';
      groups.putIfAbsent(key, () => []).add(t);
    }
    final entries = groups.values.toList();

    return GlassScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
            child: Row(
              children: [
                GlassIconButton(icon: Icons.arrow_back_ios_new_rounded, size: 40, iconSize: 18, onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('下载管理', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: GlassPalette.ink)),
                ),
                if (tasks.any((t) => t.status == DownloadStatus.done))
                  TextButton(onPressed: () async => _service.clearCompleted(), child: const Text('清理已完成', style: TextStyle(fontSize: 12, color: GlassPalette.inkSoft))),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const GlassLoading()
                : entries.isEmpty
                    ? const GlassEmpty(message: '暂无下载任务', icon: Icons.download_done_rounded)
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final list = entries[index];
                          final first = list.first;
                          final done = list.where((t) => t.status == DownloadStatus.done).length;
                          final downloading = list.where((t) => t.status == DownloadStatus.downloading).length;
                          return GlassCard(
                            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DownloadDetailPage(vodId: first.vodId, mid: first.mid, title: first.vodName.isNotEmpty ? first.vodName : first.name, poster: first.poster))),
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: first.poster.isNotEmpty
                                      ? CachedNetworkImage(imageUrl: first.poster, width: 56, height: 74, fit: BoxFit.cover, errorWidget: (_, __, ___) => _fallback())
                                      : _fallback(),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(first.vodName.isNotEmpty ? first.vodName : first.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: GlassPalette.ink)),
                                      const SizedBox(height: 6),
                                      Text('${first.categoryLabel} · ${list.length}个任务 · $done已完成${downloading > 0 ? ' · $downloading下载中' : ''}', style: const TextStyle(fontSize: 12, color: GlassPalette.inkFaint)),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded, color: GlassPalette.inkFaint),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _fallback() => Container(width: 56, height: 74, color: GlassPalette.glassFillStrong, child: const Icon(Icons.movie_outlined, color: GlassPalette.inkFaint));
}

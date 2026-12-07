import 'package:flutter/material.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/models/content_models.dart';
import 'pc_detail_page.dart';
import 'pc_theme.dart';
import 'pc_window_controls.dart';

class PcHistoryPage extends StatefulWidget {
  const PcHistoryPage({super.key});

  @override
  State<PcHistoryPage> createState() => _PcHistoryPageState();
}

class _PcHistoryPageState extends State<PcHistoryPage> {
  final _api = MobileApi.instance;
  bool _loading = true;
  String? _error;
  List<HistoryItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _api.fetchHistory(limit: 100);
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _open(HistoryItem item) {
    if (item.vodId <= 0) return;
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => PcDetailPage(vodId: item.vodId)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PcColors.bg,
      body: Column(
        children: [
          _TopBar(
            title: '历史记录',
            onBack: () => Navigator.of(context).maybePop(),
            onRefresh: _load,
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              style: const TextStyle(color: PcColors.textSoft),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('重试')),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(
        child: Text('暂无历史记录', style: TextStyle(color: PcColors.textFaint)),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        childAspectRatio: 0.62,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: _items.length,
      itemBuilder: (context, index) {
        final item = _items[index];
        final remark = item.remarks.isNotEmpty
            ? item.remarks
            : (item.episodeIndex > 0 ? '看到第${item.episodeIndex}集' : '');
        return GestureDetector(
          onTap: () => _open(item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ColoredBox(
                    color: PcColors.surface,
                    child: item.pic.isNotEmpty
                        ? Image.network(
                            item.pic,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            errorBuilder: (_, _, _) => const Center(
                              child: Icon(
                                Icons.movie_outlined,
                                color: PcColors.textFaint,
                              ),
                            ),
                          )
                        : const Center(
                            child: Icon(
                              Icons.movie_outlined,
                              color: PcColors.textFaint,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.name.isEmpty ? '未命名' : item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: PcColors.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                remark,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: PcColors.textFaint, fontSize: 12),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.onBack,
    required this.onRefresh,
  });
  final String title;
  final VoidCallback onBack;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: PcColors.surface,
        border: Border(bottom: BorderSide(color: PcColors.line)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded, color: PcColors.text),
            tooltip: '返回',
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: PcColors.text,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded, color: PcColors.textSoft),
            tooltip: '刷新',
          ),
          const SizedBox(width: 8),
          const PcWindowControls(),
        ],
      ),
    );
  }
}

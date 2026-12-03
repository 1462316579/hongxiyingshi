import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/content_models.dart';
import '../core/models/json_utils.dart';
import '../core/navigation.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';
import 'detail_page.dart';

String _formatTimestamp(dynamic value) {
  final timestamp = asInt(value);
  if (timestamp <= 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(
    timestamp > 100000000000 ? timestamp : timestamp * 1000,
  );
  final now = DateTime.now();
  final diff = now.difference(date);
  if (diff.inMinutes < 1) return '刚刚';
  if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
  if (diff.inDays < 1) return '${diff.inHours} 小时前';
  if (diff.inDays < 7) return '${diff.inDays} 天前';
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

/// 消息中心：公告、回复、收到的赞、系统通知和反馈记录。
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage>
    with SingleTickerProviderStateMixin {
  static const _tabs = ['公告', '回复我的', '收到的赞', '系统通知', '反馈记录'];

  late final TabController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TabController(
      length: _tabs.length,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, _tabs.length - 1),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                const Text(
                '消息中心',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: GlassPalette.ink,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: LiquidGlass(
              radius: 999,
              blur: 12,
              padding: const EdgeInsets.all(4),
              child: TabBar(
                controller: _controller,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: Colors.white,
                unselectedLabelColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.70),
                labelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(fontSize: 12.5),
                indicator: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: GlassPalette.primaryGradient,
                ),
                isScrollable: true,
                tabs: [for (final label in _tabs) Tab(text: label)],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _controller,
              children: const [
                _NoticeTab(),
                _MessageTab(type: 'reply', emptyLabel: '暂无回复我的消息'),
                _MessageTab(type: 'like', emptyLabel: '暂无收到的赞'),
                _MessageTab(type: 'system', emptyLabel: '暂无系统通知'),
                _FeedbackTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedbackTab extends StatefulWidget {
  const _FeedbackTab();

  @override
  State<_FeedbackTab> createState() => _FeedbackTabState();
}

class _FeedbackTabState extends State<_FeedbackTab>
    with AutomaticKeepAliveClientMixin {
  final _api = MobileApi.instance;
  List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load(refresh: true);
  }

  Future<void> _load({bool refresh = false}) async {
    if (refresh) {
      _page = 1;
      _hasMore = true;
      _loading = true;
      _error = null;
    } else {
      if (_loadingMore || !_hasMore) return;
      _loadingMore = true;
    }
    if (mounted) setState(() {});
    try {
      final result = await _api.fetchUserFeedback(page: _page, limit: 20);
      if (!mounted) return;
      setState(() {
        if (refresh) _items = [];
        _items.addAll(result.items);
        _hasMore = result.items.length >= 20;
        _page += 1;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading && _items.isEmpty) return const GlassLoading();
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(
        message: _error!,
        onRetry: () => _load(refresh: true),
      );
    }
    if (_items.isEmpty) {
      return const GlassEmpty(
        message: '暂无反馈记录',
        icon: Icons.feedback_outlined,
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollEndNotification &&
              notification.metrics.pixels >=
                  notification.metrics.maxScrollExtent - 160) {
            _load();
          }
          return false;
        },
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 100),
          itemCount: _items.length + (_loadingMore ? 1 : 0),
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            if (index >= _items.length) {
              return const Center(child: CircularProgressIndicator());
            }
            final item = _items[index];
            final reply = asString(item['reply_content']);
            return _MessageCard(
              title: reply.isEmpty ? '反馈已提交' : '收到反馈回复',
              content: [
                asString(item['content']),
                if (reply.isNotEmpty) '回复：$reply',
              ].where((text) => text.isNotEmpty).join('\n'),
              time: _formatTimestamp(item['create_time']),
              icon: reply.isEmpty
                  ? Icons.feedback_outlined
                  : Icons.mark_chat_read_outlined,
            );
          },
        ),
      ),
    );
  }
}

class _NoticeTab extends StatefulWidget {
  const _NoticeTab();

  @override
  State<_NoticeTab> createState() => _NoticeTabState();
}

class _NoticeTabState extends State<_NoticeTab>
    with AutomaticKeepAliveClientMixin {
  final _api = MobileApi.instance;
  List<NoticeItem> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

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
      final result = await _api.fetchNotices(limit: 30);
      if (!mounted) return;
      setState(() => _items = result.items);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const GlassLoading();
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: _load);
    }
    if (_items.isEmpty) {
      return const GlassEmpty(
        message: '暂无公告',
        icon: Icons.campaign_outlined,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 100),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final notice = _items[index];
          return _MessageCard(
            title: notice.title,
            content: notice.content,
            time: _formatTimestamp(notice.time),
            icon: Icons.campaign_rounded,
            onTap: () => openGlassPage(
              context,
              NoticeDetailPage(noticeId: notice.id, fallback: notice),
            ),
          );
        },
      ),
    );
  }
}

class _MessageTab extends StatefulWidget {
  const _MessageTab({required this.type, required this.emptyLabel});

  final String type;
  final String emptyLabel;

  @override
  State<_MessageTab> createState() => _MessageTabState();
}

class _MessageTabState extends State<_MessageTab>
    with AutomaticKeepAliveClientMixin {
  final _api = MobileApi.instance;
  List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load(refresh: true);
  }

  Future<void> _load({bool refresh = false}) async {
    if (refresh) {
      _page = 1;
      _hasMore = true;
      _loading = true;
      _error = null;
    } else {
      if (_loadingMore || !_hasMore) return;
      _loadingMore = true;
    }
    if (mounted) setState(() {});
    try {
      final result = await _api.fetchMessages(
        type: widget.type,
        page: _page,
        limit: 20,
      );
      if (!mounted) return;
      setState(() {
        if (refresh) _items = [];
        _items.addAll(result.items);
        _hasMore = result.items.length >= 20;
        _page += 1;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  String _time(dynamic value) => _formatTimestamp(value);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const GlassLoading();
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(
        message: _error!,
        onRetry: () => _load(refresh: true),
      );
    }
    if (_items.isEmpty) {
      return GlassEmpty(
        message: widget.emptyLabel,
        icon: Icons.notifications_none_rounded,
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n is ScrollEndNotification &&
              n.metrics.pixels >= n.metrics.maxScrollExtent - 160) {
            _load();
          }
          return false;
        },
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 100),
          itemCount: _items.length + (_loadingMore ? 1 : 0),
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            if (index >= _items.length) {
              return const Padding(
                padding: EdgeInsets.all(18),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final item = _items[index];
            final vodId = asInt(item['vod_id']);
            final title = asString(item['title'], '通知');
            final content = asString(item['content']);
            return _MessageCard(
              title: title,
              content: content,
              time: _time(item['create_time']),
              icon: widget.type == 'like'
                  ? Icons.favorite_rounded
                  : widget.type == 'reply'
                      ? Icons.chat_bubble_rounded
                      : Icons.notifications_rounded,
              onTap: vodId > 0
                  ? () => openGlassPage(context, DetailPage(vodId: vodId))
                  : null,
            );
          },
        ),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.title,
    required this.content,
    required this.time,
    required this.icon,
    this.onTap,
  });

  final String title;
  final String content;
  final String time;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 12,
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: GlassPalette.accent.withValues(alpha: 0.16),
                ),
                child: Icon(icon, size: 18, color: GlassPalette.accent),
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
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: GlassPalette.ink,
                            ),
                          ),
                        ),
                        if (time.isNotEmpty)
                          Text(
                            time,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: GlassPalette.inkFaint,
                            ),
                          ),
                      ],
                    ),
                    if (content.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        content.replaceAll(RegExp(r'<[^>]+>'), ''),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: GlassPalette.inkSoft,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 公告详情。
class NoticeDetailPage extends StatefulWidget {
  const NoticeDetailPage({
    super.key,
    required this.noticeId,
    this.fallback,
  });

  final int noticeId;
  final NoticeItem? fallback;

  @override
  State<NoticeDetailPage> createState() => _NoticeDetailPageState();
}

class _NoticeDetailPageState extends State<NoticeDetailPage> {
  final _api = MobileApi.instance;
  NoticeItem? _notice;

  @override
  void initState() {
    super.initState();
    _notice = widget.fallback;
    _load();
  }

  Future<void> _load() async {
    if (widget.noticeId <= 0) return;
    try {
      final data = await _api.fetchNoticeDetail(widget.noticeId);
      if (!mounted) return;
      final item = NoticeItem.fromJson(data);
      if (item.id > 0) setState(() => _notice = item);
    } catch (_) {
      // 使用列表里的回退数据。
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = _notice;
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
                const Text(
                  '公告详情',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: GlassPalette.ink,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: notice == null
                ? const GlassLoading()
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 60),
                    children: [
                      Text(
                        notice.title,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: GlassPalette.ink,
                        ),
                      ),
                      if (notice.time > 0) ...[
                        const SizedBox(height: 6),
                        Text(
                          _formatTimestamp(notice.time),
                          style: const TextStyle(
                            fontSize: 11,
                            color: GlassPalette.inkFaint,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Text(
                        notice.content.replaceAll(RegExp(r'<[^>]+>'), ''),
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.8,
                          color: GlassPalette.inkSoft,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

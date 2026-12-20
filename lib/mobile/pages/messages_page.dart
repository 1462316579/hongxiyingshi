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

String _formatCount(int n) {
  if (n <= 0) return '';
  if (n > 99) return '99+';
  return '$n';
}

/// 消息中心：公告、回复、收到的赞、系统通知和反馈记录。
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  final _api = MobileApi.instance;
  Map<String, int> _unread = const {
    'total': 0,
    'reply': 0,
    'like': 0,
    'system': 0,
  };

  @override
  void initState() {
    super.initState();
    _loadUnread();
  }

  Future<void> _loadUnread() async {
    try {
      final counts = await _api.fetchUnreadMessageCounts();
      if (!mounted) return;
      setState(() => _unread = counts);
    } catch (_) {}
  }

  Future<void> _markAllRead() async {
    try {
      await _api.markAllMessagesRead();
      if (!mounted) return;
      setState(
        () => _unread = const {'total': 0, 'reply': 0, 'like': 0, 'system': 0},
      );
      showGlassMessage(context, '已全部标记为已读');
    } catch (e) {
      if (!mounted) return;
      showGlassMessage(context, '操作失败：$e');
    }
  }

  Future<void> _openPage(Widget page) async {
    await openGlassPage(context, page);
    _loadUnread();
  }

  @override
  Widget build(BuildContext context) {
    final items = <_MessageMenuItem>[
      _MessageMenuItem(
        title: '公告',
        subtitle: '查看平台公告',
        icon: Icons.campaign_rounded,
        page: const NoticeListPage(),
        badge: 0,
      ),
      _MessageMenuItem(
        title: '回复我的',
        subtitle: '查看评论回复',
        icon: Icons.chat_bubble_rounded,
        page: const MessageListPage(
          type: 'reply',
          title: '回复我的',
          emptyLabel: '暂无回复我的消息',
        ),
        badge: _unread['reply'] ?? 0,
      ),
      _MessageMenuItem(
        title: '收到的赞',
        subtitle: '查看点赞消息',
        icon: Icons.favorite_rounded,
        page: const MessageListPage(
          type: 'like',
          title: '收到的赞',
          emptyLabel: '暂无收到的赞',
        ),
        badge: _unread['like'] ?? 0,
      ),
      _MessageMenuItem(
        title: '系统通知',
        subtitle: '查看系统消息',
        icon: Icons.notifications_rounded,
        page: const MessageListPage(
          type: 'system',
          title: '系统通知',
          emptyLabel: '暂无系统通知',
        ),
        badge: _unread['system'] ?? 0,
      ),
      _MessageMenuItem(
        title: '反馈记录',
        subtitle: '查看我的反馈与回复',
        icon: Icons.feedback_outlined,
        page: const FeedbackListPage(),
        badge: 0,
      ),
    ];

    return GlassScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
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
                    '消息中心',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _markAllRead,
                  child: const Text(
                    '一键已读',
                    style: TextStyle(
                      color: GlassPalette.accent,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                final badgeText = _formatCount(item.badge);
                return LiquidGlass(
                  radius: GlassPalette.radiusMd,
                  blur: 12,
                  padding: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
                    onTap: () => _openPage(item.page),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: GlassPalette.accent.withValues(
                                    alpha: 0.14,
                                  ),
                                ),
                                child: Icon(
                                  item.icon,
                                  color: GlassPalette.accent,
                                  size: 20,
                                ),
                              ),
                              if (badgeText.isNotEmpty)
                                Positioned(
                                  right: -6,
                                  top: -6,
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 18,
                                      minHeight: 18,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFF3B30),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      badgeText,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        height: 1,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.subtitle,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.65),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (badgeText.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Text(
                                badgeText,
                                style: const TextStyle(
                                  color: Color(0xFFFF3B30),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: 0.45),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageMenuItem {
  const _MessageMenuItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.page,
    this.badge = 0,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget page;
  final int badge;
}

class NoticeListPage extends StatefulWidget {
  const NoticeListPage({super.key});

  @override
  State<NoticeListPage> createState() => _NoticeListPageState();
}

class _NoticeListPageState extends State<NoticeListPage> {
  final _api = MobileApi.instance;
  List<NoticeItem> _items = const [];
  bool _loading = true;
  String? _error;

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
    return GlassScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PageHeader(
            title: '公告',
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) return const GlassLoading();
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: _load);
    }
    if (_items.isEmpty) {
      return const GlassEmpty(message: '暂无公告', icon: Icons.campaign_outlined);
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

class MessageListPage extends StatefulWidget {
  const MessageListPage({
    super.key,
    required this.type,
    required this.title,
    required this.emptyLabel,
  });

  final String type;
  final String title;
  final String emptyLabel;

  @override
  State<MessageListPage> createState() => _MessageListPageState();
}

class _MessageListPageState extends State<MessageListPage> {
  final _api = MobileApi.instance;
  List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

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

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PageHeader(
            title: widget.title,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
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
              time: _formatTimestamp(item['create_time']),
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

class FeedbackListPage extends StatefulWidget {
  const FeedbackListPage({super.key});

  @override
  State<FeedbackListPage> createState() => _FeedbackListPageState();
}

class _FeedbackListPageState extends State<FeedbackListPage> {
  final _api = MobileApi.instance;
  List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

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
    return GlassScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PageHeader(
            title: '反馈记录',
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _items.isEmpty) return const GlassLoading();
    if (_error != null && _items.isEmpty) {
      return GlassErrorView(
        message: _error!,
        onRetry: () => _load(refresh: true),
      );
    }
    if (_items.isEmpty) {
      return const GlassEmpty(message: '暂无反馈记录', icon: Icons.feedback_outlined);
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

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, required this.onBack});
  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
      child: Row(
        children: [
          GlassIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            size: 40,
            iconSize: 18,
            onTap: onBack,
          ),
          const SizedBox(width: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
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
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (time.isNotEmpty)
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Theme.of(context).colorScheme.onSurface
                                  .withValues(alpha: 0.55),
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
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.72),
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
  const NoticeDetailPage({super.key, required this.noticeId, this.fallback});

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
                Text(
                  '公告详情',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface,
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
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      if (notice.time > 0) ...[
                        const SizedBox(height: 6),
                        Text(
                          _formatTimestamp(notice.time),
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SelectableText(
                        notice.content
                            .replaceAll(RegExp(r'<[^>]+>'), '')
                            .trim(),
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.7,
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.85),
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

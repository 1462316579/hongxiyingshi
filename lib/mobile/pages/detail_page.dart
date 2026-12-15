import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/content_models.dart';
import '../core/models/video.dart';

class DetailPage extends StatefulWidget {
  const DetailPage({super.key, required this.vodId});
  final int vodId;

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  final _api = MobileApi.instance;
  VideoDetail? _detail;
  bool _loading = true;
  String? _error;

  final List<CommentItem> _comments = [];
  bool _commentsLoading = false;
  bool _commentsLoadingMore = false;
  String? _commentsError;
  int _commentsPage = 0;
  int _commentsPages = 1;

  final List<Map<String, dynamic>> _reviews = [];
  bool _reviewsLoading = false;
  bool _reviewsLoadingMore = false;
  String? _reviewsError;
  int _reviewsPage = 0;
  int _reviewsPages = 1;

  int _tab = 0; // 0 comments, 1 reviews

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
      final detail = await _api.fetchDetail(widget.vodId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
      _loadComments(refresh: true);
      _loadReviews(refresh: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadComments({bool refresh = false}) async {
    if (_commentsLoading || _commentsLoadingMore) return;
    if (!refresh && _commentsPage >= _commentsPages && _commentsPage > 0) return;
    final next = refresh ? 1 : _commentsPage + 1;
    setState(() {
      if (refresh) {
        _commentsLoading = true;
        _commentsError = null;
      } else {
        _commentsLoadingMore = true;
      }
    });
    try {
      final res = await _api.fetchComments(widget.vodId, page: next, limit: 20);
      if (!mounted) return;
      setState(() {
        if (refresh) _comments.clear();
        _comments.addAll(res.items);
        _commentsPage = res.page;
        _commentsPages = res.pages == 0 ? 1 : res.pages;
        _commentsLoading = false;
        _commentsLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _commentsError = e.toString();
        _commentsLoading = false;
        _commentsLoadingMore = false;
      });
    }
  }

  Future<void> _loadReviews({bool refresh = false}) async {
    if (_reviewsLoading || _reviewsLoadingMore) return;
    if (!refresh && _reviewsPage >= _reviewsPages && _reviewsPage > 0) return;
    final next = refresh ? 1 : _reviewsPage + 1;
    setState(() {
      if (refresh) {
        _reviewsLoading = true;
        _reviewsError = null;
      } else {
        _reviewsLoadingMore = true;
      }
    });
    try {
      final res = await _api.fetchReviews(widget.vodId, page: next, limit: 20);
      if (!mounted) return;
      setState(() {
        if (refresh) _reviews.clear();
        _reviews.addAll(res.items);
        _reviewsPage = res.page;
        _reviewsPages = res.pages == 0 ? 1 : res.pages;
        _reviewsLoading = false;
        _reviewsLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reviewsError = e.toString();
        _reviewsLoading = false;
        _reviewsLoadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _load, child: const Text('重试')),
                      ],
                    ),
                  ),
                )
              : d == null
                  ? const SizedBox.shrink()
                  : CustomScrollView(
                      slivers: [
                        SliverAppBar(
                          pinned: true,
                          expandedHeight: 320,
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          title: Text(
                            d.item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          flexibleSpace: FlexibleSpaceBar(
                            background: Stack(
                              fit: StackFit.expand,
                              children: [
                                CachedNetworkImage(
                                  imageUrl: _api.imageUrl(d.item.pic),
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) => Container(color: Colors.black12),
                                ),
                                const DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [Colors.transparent, Color(0xAA000000)],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(child: _buildInfo(d)),
                        SliverToBoxAdapter(child: _buildTabs()),
                        if (_tab == 0) _buildCommentsSliver() else _buildReviewsSliver(),
                        SliverToBoxAdapter(child: const SizedBox(height: 24)),
                      ],
                    ),
    );
  }

  Widget _buildInfo(VideoDetail d) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(d.item.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (d.item.remarks.isNotEmpty) _tag(d.item.remarks),
              if (d.year.isNotEmpty) _tag(d.year),
              if (d.area.isNotEmpty) _tag(d.area),
              if (d.lang.isNotEmpty) _tag(d.lang),
              if (d.score > 0) _tag('${d.score.toStringAsFixed(1)}分'),
            ],
          ),
          const SizedBox(height: 16),
          if (d.director.isNotEmpty) _meta('导演', d.director),
          if (d.actor.isNotEmpty) _meta('主演', d.actor),
          const SizedBox(height: 12),
          const Text('简介', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            d.content.isNotEmpty ? d.content : (d.blurb.isNotEmpty ? d.blurb : '暂无简介'),
            style: const TextStyle(fontSize: 14, height: 1.7, color: Color(0xFF444444)),
          ),
        ],
      ),
    );
  }

  Widget _buildTabs() {
    Widget tab(String label, int index) {
      final selected = _tab == index;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _tab = index),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? const Color(0xFF111111) : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? const Color(0xFF111111) : const Color(0xFF888888),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFEAEAEA))),
      ),
      child: Row(children: [tab('评论', 0), tab('影评', 1)]),
    );
  }

  Widget _buildCommentsSliver() {
    if (_commentsLoading) {
      return const SliverToBoxAdapter(
        child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      );
    }
    if (_commentsError != null && _comments.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: TextButton(onPressed: () => _loadComments(refresh: true), child: const Text('加载评论失败，点击重试'))),
        ),
      );
    }
    if (_comments.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('暂无评论', style: TextStyle(color: Color(0xFF888888))))),
      );
    }
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index == _comments.length) {
            if (_commentsPage < _commentsPages) {
              _loadComments();
              return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
            }
            return const SizedBox.shrink();
          }
          final c = _comments[index];
          return _commentTile(c);
        },
        childCount: _comments.length + 1,
      ),
    );
  }

  Widget _commentTile(CommentItem c) {
    final avatar = c.avatar.trim();
    final hasAvatar = avatar.isNotEmpty && avatar != 'null' && (avatar.startsWith('http://') || avatar.startsWith('https://'));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0xFFECEFF3),
            backgroundImage: hasAvatar ? CachedNetworkImageProvider(avatar) : null,
            child: hasAvatar ? null : const Icon(Icons.person, size: 18, color: Color(0xFF9CA3AF)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF555555))),
                const SizedBox(height: 4),
                Text(c.content, style: const TextStyle(fontSize: 14, height: 1.6, color: Color(0xFF222222))),
                const SizedBox(height: 6),
                Text(_formatTime(c.time), style: const TextStyle(fontSize: 12, color: Color(0xFF999999))),
                if (c.replies.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(8)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: c.replies.take(3).map((r) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('${r.name}：${r.content}', style: const TextStyle(fontSize: 12, color: Color(0xFF666666), height: 1.5)),
                      )).toList(),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFECECEC)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewsSliver() {
    if (_reviewsLoading) {
      return const SliverToBoxAdapter(
        child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      );
    }
    if (_reviewsError != null && _reviews.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: TextButton(onPressed: () => _loadReviews(refresh: true), child: const Text('加载影评失败，点击重试'))),
        ),
      );
    }
    if (_reviews.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('暂无影评', style: TextStyle(color: Color(0xFF888888))))),
      );
    }
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index == _reviews.length) {
            if (_reviewsPage < _reviewsPages) {
              _loadReviews();
              return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
            }
            return const SizedBox.shrink();
          }
          final r = _reviews[index];
          final name = (r['user_name'] ?? r['comment_name'] ?? r['name'] ?? '匿名用户').toString();
          final content = (r['review_content'] ?? r['comment_content'] ?? r['content'] ?? '').toString();
          final score = double.tryParse((r['review_score'] ?? r['score'] ?? 0).toString()) ?? 0;
          final time = int.tryParse((r['review_time'] ?? r['comment_time'] ?? r['time'] ?? 0).toString()) ?? 0;
          final avatar = (r['user_portrait'] ?? r['avatar'] ?? '').toString().trim();
          final hasAvatar = avatar.isNotEmpty && avatar != 'null' && (avatar.startsWith('http://') || avatar.startsWith('https://'));
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: const Color(0xFFECEFF3),
                  backgroundImage: hasAvatar ? CachedNetworkImageProvider(avatar) : null,
                  child: hasAvatar ? null : const Icon(Icons.person, size: 18, color: Color(0xFF9CA3AF)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF555555)))),
                          if (score > 0) Text('${score.toStringAsFixed(1)}分', style: const TextStyle(fontSize: 12, color: Color(0xFFF59E0B), fontWeight: FontWeight.w600)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(content.isEmpty ? '（无内容）' : content, style: const TextStyle(fontSize: 14, height: 1.6, color: Color(0xFF222222))),
                      const SizedBox(height: 6),
                      Text(_formatTime(time), style: const TextStyle(fontSize: 12, color: Color(0xFF999999))),
                      const SizedBox(height: 12),
                      const Divider(height: 1, color: Color(0xFFECECEC)),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
        childCount: _reviews.length + 1,
      ),
    );
  }

  String _formatTime(int ts) {
    if (ts <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts > 1000000000000 ? ts : ts * 1000);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12, color: Color(0xFF555555))),
    );
  }

  Widget _meta(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 13, color: Color(0xFF666666), height: 1.5),
          children: [
            TextSpan(text: '$label：', style: const TextStyle(color: Color(0xFF222222), fontWeight: FontWeight.w600)),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }
}

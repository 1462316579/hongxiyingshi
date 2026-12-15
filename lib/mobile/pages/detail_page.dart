import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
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
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  d.item.name,
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                                ),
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
                                const Text(
                                  '简介',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  d.content.isNotEmpty ? d.content : (d.blurb.isNotEmpty ? d.blurb : '暂无简介'),
                                  style: const TextStyle(fontSize: 14, height: 1.7, color: Color(0xFF444444)),
                                ),
                                const SizedBox(height: 24),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
    );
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

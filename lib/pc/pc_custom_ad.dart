import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../mobile/core/api/mobile_api.dart';

class PcCustomAd extends StatefulWidget {
  final int position;
  final double height;
  const PcCustomAd({super.key, required this.position, this.height = 90});

  @override
  State<PcCustomAd> createState() => _PcCustomAdState();
}

class _PcCustomAdState extends State<PcCustomAd> {
  List<Map<String, dynamic>> _ads = const [];
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await MobileApi.instance.fetchAdvertConfig(platform: 'pc');
      final adv = res['adverts'];
      if (adv is! List || !mounted) return;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final mode = isDark ? 2 : 1;
      final list = adv
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) {
            final p = int.tryParse('${e['position'] ?? 0}') ?? 0;
            final m = int.tryParse('${e['ui_mode'] ?? 0}') ?? 0;
            final content = (e['content'] ?? '').toString().trim();
            return p == widget.position &&
                (m == 0 || m == mode) &&
                content.isNotEmpty;
          })
          .toList();
      if (mounted) setState(() => _ads = list);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_ads.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SizedBox(
        height: widget.height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _ads.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, i) {
            final ad = _ads[i];
            final img = (ad['content'] ?? '').toString();
            final link = (ad['req_content'] ?? '').toString();
            return GestureDetector(
              onTap: () async {
                final uri = Uri.tryParse(link);
                if (uri != null)
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  img,
                  height: widget.height,
                  width: _ads.length == 1 ? 800 : 360,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    width: 240,
                    height: widget.height,
                    color: Colors.black12,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

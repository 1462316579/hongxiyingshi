import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class SearchResultCard extends StatelessWidget {
  const SearchResultCard({
    super.key,
    required this.title,
    required this.imageUrl,
    required this.onTap,
    this.keyword = '',
    this.remarks = '',
    this.area = '',
    this.year = '',
    this.typeName = '',
    this.director = '',
    this.actor = '',
    this.actionLabel = '立即播放',
    this.onAction,
  });

  final String title;
  final String imageUrl;
  final VoidCallback onTap;
  final String keyword;
  final String remarks;
  final String area;
  final String year;
  final String typeName;
  final String director;
  final String actor;
  final String actionLabel;
  final VoidCallback? onAction;

  String _normalizeRemarks(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return '';
    // 1|周日19:30更 -> 取后半段有意义的更新信息
    final pipe = t.split('|');
    final base = pipe.length > 1 ? pipe.last.trim() : t;
    // 13全集 / 25全集 / 12全
    final mFull = RegExp(r'^(\d+)\s*全集?$').firstMatch(base);
    if (mFull != null) return '全${mFull.group(1)}集';
    final mEp = RegExp(r'^(\d+)\s*集$').firstMatch(base);
    if (mEp != null) return '${mEp.group(1)}集';
    final mUpdate = RegExp(r'更新至?\s*(\d+)').firstMatch(base);
    if (mUpdate != null) return '更新至${mUpdate.group(1)}集';
    return base;
  }

  String _normalizePeople(String raw) {
    var t = raw.trim();
    if (t.isEmpty) return '';
    t = t.replaceAll('；', ',').replaceAll(';', ',').replaceAll('、', ',').replaceAll('/', ',');
    final parts = t
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return parts.join(' / ');
  }

  List<InlineSpan> _highlight(String text, TextStyle base, Color highlight) {
    final q = keyword.trim();
    if (q.isEmpty) return [TextSpan(text: text, style: base)];
    final lower = text.toLowerCase();
    final ql = q.toLowerCase();
    final spans = <InlineSpan>[];
    int start = 0;
    while (true) {
      final idx = lower.indexOf(ql, start);
      if (idx < 0) {
        spans.add(TextSpan(text: text.substring(start), style: base));
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx), style: base));
      }
      spans.add(TextSpan(
        text: text.substring(idx, idx + q.length),
        style: base.copyWith(color: highlight, fontWeight: FontWeight.w700),
      ));
      start = idx + q.length;
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F1F) : Colors.white;
    final titleColor = isDark ? Colors.white : const Color(0xFF111827);
    final subColor = isDark ? Colors.white70 : const Color(0xFF6B7280);
    final tagBg = isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF2F3F5);
    const accent = Color(0xFF2F7BFF);
    final remark = _normalizeRemarks(remarks);
    final metaParts = <String>[
      if (area.trim().isNotEmpty) area.trim(),
      if (year.trim().isNotEmpty) year.trim(),
      if (typeName.trim().isNotEmpty) typeName.trim(),
    ];
    final directorText = _normalizePeople(director);
    final actorText = _normalizePeople(actor);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Material(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 108,
                  child: AspectRatio(
                    aspectRatio: 3 / 4.1,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (imageUrl.isNotEmpty)
                            CachedNetworkImage(
                              imageUrl: imageUrl,
                              fit: BoxFit.cover,
                              fadeInDuration: Duration.zero,
                              fadeOutDuration: Duration.zero,
                              placeholder: (_, _) => Container(color: tagBg),
                              errorWidget: (_, _, _) => Container(
                                color: tagBg,
                                alignment: Alignment.center,
                                child: Icon(Icons.image_not_supported_outlined,
                                    color: subColor, size: 28),
                              ),
                            )
                          else
                            Container(color: tagBg),
                          if (remark.isNotEmpty)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(6, 18, 6, 6),
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [Colors.transparent, Color(0xB3000000)],
                                  ),
                                ),
                                child: Align(
                                  alignment: Alignment.bottomLeft,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0x66000000),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      remark,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 136),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: _highlight(
                              title,
                              TextStyle(color: titleColor, fontSize: 16, fontWeight: FontWeight.w600, height: 1.25),
                              accent,
                            ),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (metaParts.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: metaParts
                                .map((t) => Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(color: tagBg, borderRadius: BorderRadius.circular(6)),
                                      child: Text(t, style: TextStyle(color: subColor, fontSize: 11, height: 1.2)),
                                    ))
                                .toList(),
                          ),
                        ],
                        if (directorText.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text('导演：$directorText', maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: subColor, fontSize: 12, height: 1.3)),
                        ],
                        if (actorText.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text('主演：$actorText', maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: subColor, fontSize: 12, height: 1.3)),
                        ],
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            height: 34,
                            child: ElevatedButton(
                              onPressed: onAction ?? onTap,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 18),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              child: Text(actionLabel),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

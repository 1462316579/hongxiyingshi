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
    this.downloadLabel = '下载',
    this.onDownload,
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
  final String downloadLabel;
  final VoidCallback? onDownload;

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
    t = t
        .replaceAll('；', ',')
        .replaceAll(';', ',')
        .replaceAll('、', ',')
        .replaceAll('/', ',');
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
      spans.add(
        TextSpan(
          text: text.substring(idx, idx + q.length),
          style: base.copyWith(color: highlight, fontWeight: FontWeight.w700),
        ),
      );
      start = idx + q.length;
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1F1F1F) : Colors.white;
    final titleColor = isDark ? Colors.white : const Color(0xFF111111);
    final subColor = isDark ? Colors.white70 : const Color(0xFF8E939A);
    final tagBg = isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF2F3F5);
    final tagColor = isDark ? Colors.white70 : const Color(0xFF7A7F87);
    final downloadBg = isDark
        ? const Color(0xFF2A2A2A)
        : const Color(0xFFF4F5F7);
    final downloadFg = isDark ? Colors.white : const Color(0xFF1A1A1A);
    const accent = Color(0xFF3276F5);
    final remark = _normalizeRemarks(remarks);
    final metaParts = <String>[
      if (typeName.trim().isNotEmpty) typeName.trim(),
      if (area.trim().isNotEmpty) area.trim(),
      if (year.trim().isNotEmpty) year.trim(),
    ];
    // De-dup while preserving order (some sources repeat type/area).
    final seen = <String>{};
    final tags = <String>[];
    for (final m in metaParts) {
      if (seen.add(m)) tags.add(m);
    }
    final directorText = _normalizePeople(director);
    final actorText = _normalizePeople(actor);

    Widget pillButton({
      required String label,
      required VoidCallback? onPressed,
      required Color bg,
      required Color fg,
      required Widget icon,
    }) {
      return Expanded(
        child: SizedBox(
          height: 42,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              backgroundColor: bg,
              foregroundColor: fg,
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [icon, const SizedBox(width: 6), Text(label)],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Material(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 102,
                      height: 142,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (imageUrl.isNotEmpty)
                              CachedNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                                fadeInDuration: Duration.zero,
                                fadeOutDuration: Duration.zero,
                                placeholder: (_, __) => Container(color: tagBg),
                                errorWidget: (_, __, ___) => Container(
                                  color: tagBg,
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.image_not_supported_outlined,
                                    color: subColor,
                                    size: 28,
                                  ),
                                ),
                              )
                            else
                              Container(color: tagBg),
                            if (remark.isNotEmpty)
                              Positioned(
                                right: 5,
                                bottom: 4,
                                child: Text(
                                  remark,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    height: 1,
                                    shadows: [
                                      Shadow(
                                        color: Color(0xD9000000),
                                        blurRadius: 3,
                                        offset: Offset(0, 1),
                                      ),
                                      Shadow(
                                        color: Color(0xE6000000),
                                        blurRadius: 1,
                                        offset: Offset(0, 0),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: _highlight(
                                title,
                                TextStyle(
                                  color: titleColor,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                  height: 1.35,
                                ),
                                accent,
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (tags.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: tags
                                  .map(
                                    (t) => Container(
                                      height: 22,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: tagBg,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        t,
                                        style: TextStyle(
                                          color: tagColor,
                                          fontSize: 12,
                                          height: 1.1,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                          if (directorText.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              '导演：$directorText',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: subColor,
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ],
                          if (actorText.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              '主演：$actorText',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: subColor,
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    pillButton(
                      label: actionLabel,
                      onPressed: onAction ?? onTap,
                      bg: accent,
                      fg: Colors.white,
                      icon: const Icon(
                        Icons.play_arrow_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    pillButton(
                      label: downloadLabel,
                      onPressed: onDownload ?? onTap,
                      bg: downloadBg,
                      fg: downloadFg,
                      icon: Icon(
                        Icons.download_rounded,
                        size: 18,
                        color: downloadFg,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

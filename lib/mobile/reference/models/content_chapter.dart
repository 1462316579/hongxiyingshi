/// 小说/漫画章节的分组数据。
///
/// 后端 `/v1/novel/chapters`、`/v1/comic/chapters` 返回的是线路分组：
/// `{sid, from, note, server, url}`，其中 `url` 用 `#` 分隔章节，
/// 用 `$` 分隔章节名和地址。这里保留线路信息，供「换线路」使用。
library;

class ContentChapter {
  final String name;
  final String url;

  const ContentChapter({required this.name, required this.url});

  Map<String, String> toMap() => <String, String>{'name': name, 'url': url};
}

class ContentChapterSource {
  final String sid;
  final String from;
  final String note;
  final String server;
  final int order;
  final List<ContentChapter> chapters;

  const ContentChapterSource({
    required this.sid,
    required this.from,
    required this.note,
    required this.server,
    required this.order,
    required this.chapters,
  });

  /// 线路显示名。优先后台备注，其次来源标识，最后按序号兜底。
  String get label {
    if (note.isNotEmpty) return note;
    if (from.isNotEmpty && from.toLowerCase() != 'direct') return from;
    return '线路$order';
  }

  /// 写入观看历史的 play_source，便于识别记录来自哪条线路。
  String get historyKey => label;

  List<Map<String, String>> get asLegacyChapters =>
      chapters.map((chapter) => chapter.toMap()).toList(growable: false);
}

/// 把后端线路列表解析成保留分组信息的章节数据。
///
/// [fallbackUnit] 用于没有章节名时的兜底文案，小说传「章」、漫画传「话」。
List<ContentChapterSource> parseChapterSources(
  dynamic sources, {
  String fallbackUnit = '集',
}) {
  if (sources is! List) return <ContentChapterSource>[];
  final result = <ContentChapterSource>[];
  for (var i = 0; i < sources.length; i++) {
    final source = sources[i];
    if (source is! Map) continue;
    final chapters = _parseChapterString(
      source['url']?.toString() ?? '',
      fallbackUnit,
    );
    if (chapters.isEmpty) continue;
    result.add(
      ContentChapterSource(
        sid: source['sid']?.toString() ?? '',
        from: source['from']?.toString() ?? '',
        note: source['note']?.toString() ?? '',
        server: source['server']?.toString() ?? '',
        order: i + 1,
        chapters: chapters,
      ),
    );
  }
  return result;
}

List<ContentChapter> _parseChapterString(String raw, String fallbackUnit) {
  final normalized = raw
      .replaceAll('\r', '')
      .replaceAll('\n', '#')
      .replaceAll(r'\/', '/');
  final result = <ContentChapter>[];
  for (final part in normalized.split('#')) {
    var value = part.trim();
    if (value.isEmpty) continue;
    var name = '';
    final sep = value.indexOf('\$');
    if (sep > 0) {
      name = value.substring(0, sep).trim();
      value = value.substring(sep + 1).trim();
    }
    if (value.isEmpty) continue;
    result.add(
      ContentChapter(
        name: name.isEmpty ? '第${result.length + 1}$fallbackUnit' : name,
        url: value,
      ),
    );
  }
  return result;
}

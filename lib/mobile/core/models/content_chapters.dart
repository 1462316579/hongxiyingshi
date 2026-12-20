/// 小说 / 漫画章节分组解析。
///
/// 后端 `/v1/novel/chapters`、`/v1/comic/chapters` 返回的是线路分组：
/// `{sid, from, note, server, url}`。其中 `url` 用 `#` 分隔章节，
/// 用 `$` 分隔章节名和地址（小说地址是正文文本链接，漫画地址是图片链接）。
class ContentChapter {
  const ContentChapter({required this.name, required this.url});

  final String name;
  final String url;
}

class ContentChapterSource {
  const ContentChapterSource({
    required this.sid,
    required this.from,
    required this.note,
    required this.server,
    required this.order,
    required this.chapters,
    this.ps = '0',
    this.parse = '',
    this.name = '',
  });

  final String sid;
  final String from;
  final String note;
  final String server;
  final int order;
  final List<ContentChapter> chapters;
  final String ps;
  final String parse;
  final String name;

  bool get needsParse => ps == '1' || ps.toLowerCase() == 'true';

  /// 线路显示名：优先 name/show/note，其次来源标识，最后按下标兜底。
  String get label {
    if (name.isNotEmpty && name.toLowerCase() != 'direct') return name;
    if (note.isNotEmpty && note.toLowerCase() != 'direct') return note;
    if (from.isNotEmpty && from.toLowerCase() != 'direct') return from;
    return '线路$order';
  }

  List<ContentChapter> get flat => chapters;
}

/// 解析后端返回的线路列表。`fallbackUnit` 用于章节无名称时的兜底文案。
List<ContentChapterSource> parseChapterSources(
  List<Map<String, dynamic>> sources, {
  String fallbackUnit = '章',
  String baseUrl = '',
}) {
  final result = <ContentChapterSource>[];
  for (var i = 0; i < sources.length; i++) {
    final source = sources[i];
    final chapters = parseChapterString(_asString(source['url']), fallbackUnit);
    if (chapters.isEmpty) continue;
    final name = _asString(source['name']).isNotEmpty
        ? _asString(source['name'])
        : _asString(source['show']);
    result.add(
      ContentChapterSource(
        sid: _asString(source['sid']),
        from: _asString(source['from']),
        note: _asString(source['note']),
        server: _asString(source['server']).isEmpty
            ? baseUrl
            : _asString(source['server']),
        order: i + 1,
        chapters: chapters,
        ps: _asString(source['ps'], '0'),
        parse: _asString(source['parse']),
        name: name,
      ),
    );
  }
  return result;
}

/// 解析单条线路的 `章节名$地址#章节名$地址` 字符串。
List<ContentChapter> parseChapterString(String raw, String fallbackUnit) {
  final normalized = raw
      .replaceAll('\r', '')
      .replaceAll('\n', '#')
      .replaceAll(r'\/', '/');
  final result = <ContentChapter>[];
  for (final part in normalized.split('#')) {
    var value = part.trim();
    if (value.isEmpty) continue;
    var name = '';
    final sep = value.indexOf(r'$');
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

/// 把漫画章节内容拆成图片列表。
List<String> parseChapterImages(String raw) {
  final normalized = raw.replaceAll('\r', '').replaceAll(r'\/', '/').trim();
  if (normalized.isEmpty) return const [];
  final parts = normalized.split(RegExp(r'[\n#,]|\$\$'));
  return parts
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList(growable: false);
}

String _asString(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  final s = value.toString().trim();
  return s.isEmpty ? fallback : s;
}

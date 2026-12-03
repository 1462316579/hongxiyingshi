import '../mobile/core/models/json_utils.dart';
import '../mobile/core/models/video.dart';

enum PcContentKind { video, drama, novel, comic }

/// PC 分类页通用内容条目。
class PcContentItem {
  const PcContentItem({
    required this.id,
    required this.title,
    required this.pic,
    required this.kind,
    this.remarks = '',
    this.subtitle = '',
    this.typeId = 0,
    this.raw = const {},
  });

  final int id;
  final String title;
  final String pic;
  final PcContentKind kind;
  final String remarks;
  final String subtitle;
  final int typeId;
  final Map<String, dynamic> raw;

  VideoItem toVideoItem() {
    return VideoItem(
      id: id,
      name: title,
      pic: pic,
      remarks: remarks,
      typeId: typeId,
    );
  }

  factory PcContentItem.fromVideo(
    VideoItem video, {
    PcContentKind kind = PcContentKind.video,
  }) {
    return PcContentItem(
      id: video.id,
      title: video.name,
      pic: video.pic,
      kind: kind,
      remarks: video.remarks,
      subtitle: [
        if (video.year.isNotEmpty) video.year,
        if (video.area.isNotEmpty) video.area,
      ].join(' · '),
      typeId: video.typeId,
      raw: const {},
    );
  }

  factory PcContentItem.fromDrama(Map<String, dynamic> json) {
    final item = VideoItem.fromJson(json);
    return PcContentItem(
      id: item.id,
      title: item.name,
      pic: item.pic,
      kind: PcContentKind.drama,
      remarks: item.remarks,
      subtitle: [
        if (item.year.isNotEmpty) item.year,
        if (item.area.isNotEmpty) item.area,
      ].join(' · '),
      typeId: item.typeId,
      raw: _stringKeyed(json),
    );
  }

  factory PcContentItem.fromNovel(Map<String, dynamic> json) {
    final id = asInt(json['art_id'] ?? json['id'] ?? json['vod_id']);
    final title = asString(
      json['art_name'] ?? json['name'] ?? json['vod_name'],
      '小说',
    );
    final pic = cleanUrl(
      json['art_pic'] ?? json['pic'] ?? json['vod_pic'] ?? json['image'],
    );
    return PcContentItem(
      id: id,
      title: title,
      pic: pic,
      kind: PcContentKind.novel,
      remarks: asString(json['art_remarks'] ?? json['remarks'] ?? json['note']),
      subtitle: asString(
        json['art_author'] ??
            json['author'] ??
            json['art_class'] ??
            json['type_name'],
      ),
      typeId: asInt(json['type_id']),
      raw: _stringKeyed(json),
    );
  }

  factory PcContentItem.fromComic(Map<String, dynamic> json) {
    final id = asInt(json['manga_id'] ?? json['id'] ?? json['art_id']);
    final title = asString(
      json['manga_name'] ?? json['name'] ?? json['art_name'],
      '漫画',
    );
    final pic = cleanUrl(
      json['manga_pic'] ?? json['pic'] ?? json['art_pic'] ?? json['image'],
    );
    return PcContentItem(
      id: id,
      title: title,
      pic: pic,
      kind: PcContentKind.comic,
      remarks: asString(
        json['manga_remarks'] ?? json['remarks'] ?? json['note'],
      ),
      subtitle: asString(
        json['manga_author'] ??
            json['author'] ??
            json['manga_class'] ??
            json['type_name'],
      ),
      typeId: asInt(json['type_id']),
      raw: _stringKeyed(json),
    );
  }

  static Map<String, dynamic> _stringKeyed(Map<dynamic, dynamic> value) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
}

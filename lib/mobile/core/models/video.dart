import 'json_utils.dart';

/// 列表 / 网格通用的视频条目。
class VideoItem {
  const VideoItem({
    required this.id,
    required this.name,
    required this.pic,
    this.remarks = '',
    this.score = 0,
    this.year = '',
    this.area = '',
    this.lang = '',
    this.typeId = 0,
    this.level = 0,
    this.seriesName,
    this.seasonNum,
  });

  final int id;
  final String name;
  final String pic;
  final String remarks;
  final double score;
  final String year;
  final String area;
  final String lang;
  final int typeId;
  final int level;

  /// 基础剧名（如 持械入宋）
  final String? seriesName;

  /// 季数（如 1、2、3…）
  final int? seasonNum;

  bool get hasScore => score > 0;

  factory VideoItem.fromJson(Map<String, dynamic> json) {
    return VideoItem(
      id: asInt(json['vod_id'] ?? json['id']),
      name: asString(json['vod_name'] ?? json['name'], '未命名影片'),
      pic: cleanUrl(
        json['vod_pic'] ??
            json['pic'] ??
            json['image_url'] ??
            json['image'] ??
            json['img'],
      ),
      remarks: asString(json['vod_remarks'] ?? json['remarks'] ?? json['note']),
      score: asDouble(json['vod_score'] ?? json['score']),
      year: asString(json['vod_year']),
      area: asString(json['vod_area']),
      lang: asString(json['vod_lang']),
      typeId: asInt(json['type_id']),
      level: asInt(json['vod_level']),
      seriesName: asString(json['series_name']).isNotEmpty
          ? asString(json['series_name'])
          : null,
      seasonNum: asInt(json['season_num']) > 0
          ? asInt(json['season_num'])
          : null,
    );
  }

  static List<VideoItem> listFrom(dynamic raw) {
    return asList(raw)
        .whereType<Map>()
        .map((item) => VideoItem.fromJson(asMap(item)))
        .where((item) => item.id > 0)
        .toList(growable: false);
  }
}

/// 首页轮播。
class BannerItem {
  const BannerItem({
    required this.vodId,
    required this.name,
    required this.imageUrl,
  });

  final int vodId;
  final String name;
  final String imageUrl;

  factory BannerItem.fromJson(Map<String, dynamic> json) {
    return BannerItem(
      vodId: asInt(json['vod_id'] ?? json['id']),
      name: asString(json['vod_name'] ?? json['name'], '精选推荐'),
      imageUrl: cleanUrl(
        json['image_url'] ??
            json['vod_pic'] ??
            json['pic'] ??
            json['image'] ??
            json['img'],
      ),
    );
  }

  static List<BannerItem> listFrom(dynamic raw) {
    return asList(raw)
        .whereType<Map>()
        .map((item) => BannerItem.fromJson(asMap(item)))
        .where((item) => item.vodId > 0)
        .toList(growable: false);
  }
}

/// 分类（type）。
class CategoryItem {
  const CategoryItem({
    required this.id,
    required this.name,
    this.en = '',
    this.parentId = 0,
    this.mid = 1,
  });

  final int id;
  final String name;
  final String en;
  final int parentId;
  final int mid;

  bool get isTopLevel => parentId == 0;

  factory CategoryItem.fromJson(Map<String, dynamic> json) {
    return CategoryItem(
      id: asInt(json['type_id']),
      name: asString(json['type_name'], '未分类'),
      en: asString(json['type_en']),
      parentId: asInt(json['type_pid']),
      mid: asInt(json['type_mid'], 1),
    );
  }

  static List<CategoryItem> listFrom(dynamic raw) {
    return asList(raw)
        .whereType<Map>()
        .map((item) => CategoryItem.fromJson(asMap(item)))
        .where((item) => item.id > 0)
        .toList(growable: false);
  }
}

/// 播放源的一集。
class PlayEpisode {
  const PlayEpisode({required this.name, required this.url});

  final String name;
  final String url;

  factory PlayEpisode.fromJson(Map<String, dynamic> json) {
    return PlayEpisode(
      name: asString(json['name'], '正片'),
      url: cleanUrl(json['url']),
    );
  }
}

/// 播放源 / 下载源。
class PlaySource {
  const PlaySource({
    required this.code,
    required this.show,
    required this.episodes,
    this.type = '',
    this.parseUrl = '',
    this.referer = '',
    this.note = '',
    this.ps = 0,
  });

  /// 后端播放器代码，例如 `m3u8`、`cycani`。
  final String code;
  final String show;
  final List<PlayEpisode> episodes;

  /// 后端下发的解析类型，仅当播放器开启解析时为 `json`。
  final String type;

  /// 解析接口地址（播放器解析接口）。
  final String parseUrl;
  final String referer;
  final String note;
  final int ps;

  bool get needsParse =>
      ps == 1 ||
      ((type.toLowerCase() == 'json' || type.toLowerCase() == 'sniff') &&
          parseUrl.isNotEmpty);

  factory PlaySource.fromJson(Map<String, dynamic> json) {
    final code = asString(json['source'] ?? json['player']);
    final note = asString(json['note']);
    final showRaw = asString(json['show'] ?? json['name']);
    String show = showRaw.isNotEmpty
        ? showRaw
        : (note.isNotEmpty ? note : code);
    // Avoid exposing raw source codes when no friendly name exists.
    if (show.isNotEmpty && show == code && note.isEmpty) {
      show = '';
    }
    if (show.isEmpty) show = code.isNotEmpty ? code : '线路';
    return PlaySource(
      code: code,
      show: show,
      type: asString(json['type']),
      parseUrl: asString(json['url'] ?? json['parse']),
      referer: asString(json['referer']),
      note: note,
      ps: asInt(json['ps']),
      episodes: asList(json['episodes'])
          .whereType<Map>()
          .map((item) => PlayEpisode.fromJson(asMap(item)))
          .where((item) => item.url.isNotEmpty)
          .toList(growable: false),
    );
  }

  static List<PlaySource> listFrom(dynamic raw) {
    return asList(raw)
        .whereType<Map>()
        .map((item) => PlaySource.fromJson(asMap(item)))
        .where((item) => item.episodes.isNotEmpty)
        .toList(growable: false);
  }
}

/// 视频详情。后端返回的是平铺字段，这里保留 raw 以便扩展。
class VideoDetail {
  const VideoDetail({
    required this.raw,
    required this.item,
    required this.playSources,
    required this.downSources,
  });

  final Map<String, dynamic> raw;
  final VideoItem item;
  final List<PlaySource> playSources;
  final List<PlaySource> downSources;

  String get content =>
      asString(raw['vod_content']).replaceAll(RegExp(r'<[^>]+>'), '');
  String get actor => asString(raw['vod_actor']);
  String get director => asString(raw['vod_director']);
  String get blurb => asString(raw['vod_blurb']);
  String get area => asString(raw['vod_area']);
  String get lang => asString(raw['vod_lang']);
  String get year => asString(raw['vod_year']);
  int get hits => asInt(raw['vod_hits']);
  int get up => asInt(raw['vod_up']);
  int get serial => asInt(raw['vod_serial']);
  bool get isEnd => asInt(raw['vod_isend']) == 1;
  double get score => asDouble(raw['vod_score']);
  int get scoreNum => asInt(raw['vod_score_num']);

  factory VideoDetail.fromJson(Map<String, dynamic> json) {
    final play = PlaySource.listFrom(json['play_list'] ?? json['player_list']);
    final down = PlaySource.listFrom(json['down_list']);
    return VideoDetail(
      raw: json,
      item: VideoItem.fromJson(json),
      playSources: play.isNotEmpty ? play : down,
      downSources: down,
    );
  }
}

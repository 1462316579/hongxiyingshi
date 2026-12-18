import 'json_utils.dart';

/// 评论。
class CommentItem {
  const CommentItem({
    required this.id,
    required this.name,
    required this.content,
    this.time = 0,
    this.likes = 0,
    this.score = 0,
    this.avatar = '',
    this.userId = 0,
    this.pid = 0,
    this.replies = const [],
  });

  final int id;
  final String name;
  final String content;
  final int time;
  final int likes;
  final int score;
  final String avatar;
  final int userId;
  final int pid;
  final List<CommentItem> replies;

  factory CommentItem.fromJson(Map<String, dynamic> json) {
    final repliesRaw = json['replies'];
    return CommentItem(
      id: asInt(json['comment_id']),
      name: asString(json['comment_name'], '匿名用户'),
      content: asString(json['comment_content']),
      time: asInt(json['comment_time']),
      likes: asInt(json['comment_up']),
      score: asInt(json['comment_score']),
      avatar: asString(
        json['user_portrait'] ?? json['user_avatar'] ?? json['avatar'],
      ),
      userId: asInt(json['user_id']),
      pid: asInt(json['comment_pid']),
      replies: repliesRaw is List
          ? repliesRaw
                .whereType<Map>()
                .map((e) => CommentItem.fromJson(asMap(e)))
                .toList(growable: false)
          : const [],
    );
  }

  static List<CommentItem> listFrom(dynamic raw) {
    return asList(raw)
        .whereType<Map>()
        .map((item) => CommentItem.fromJson(asMap(item)))
        .where((item) => item.id > 0 || item.content.isNotEmpty)
        .toList(growable: false);
  }
}

/// 收藏条目。
class FavoriteItem {
  const FavoriteItem({
    required this.favoriteId,
    required this.vodId,
    required this.name,
    required this.pic,
    this.remarks = '',
    this.time = 0,
    this.mid = 1,
  });

  final int favoriteId;
  final int vodId;
  final String name;
  final String pic;
  final String remarks;
  final int time;
  final int mid;

  factory FavoriteItem.fromJson(Map<String, dynamic> json) {
    return FavoriteItem(
      favoriteId: asInt(
        json['favorite_id'] ?? json['like_id'] ?? json['ulog_id'],
      ),
      vodId: asInt(json['vod_id'] ?? json['ulog_rid']),
      name: asString(
        json['vod_name'] ?? json['art_name'] ?? json['manga_name'],
        '未命名',
      ),
      pic: cleanUrl(
        json['vod_pic'] ??
            json['art_pic'] ??
            json['manga_pic'] ??
            json['pic'] ??
            json['vod_pic_thumb'],
      ),
      remarks: asString(
        json['vod_remarks'] ?? json['art_remarks'] ?? json['manga_remarks'],
      ),
      time: asInt(json['create_time'] ?? json['ulog_time'] ?? json['add_time']),
      mid: asInt(json['mid'], 1),
    );
  }

  static List<FavoriteItem> listFrom(dynamic raw) {
    return asList(raw)
        .whereType<Map>()
        .map((item) => FavoriteItem.fromJson(asMap(item)))
        .where((item) => item.vodId > 0)
        .toList(growable: false);
  }
}

/// 观看历史。
class HistoryItem {
  const HistoryItem({
    required this.id,
    required this.vodId,
    required this.name,
    required this.pic,
    this.remarks = '',
    this.episodeIndex = 0,
    this.progress = 0,
    this.duration = 0,
    this.time = 0,
    this.playSource = '',
    this.mid = 1,
  });

  final int id;
  final int vodId;
  final String name;
  final String pic;
  final String remarks;
  final int episodeIndex;
  final int progress;
  final int duration;
  final int time;
  final String playSource;
  final int mid;

  double get percent {
    if (duration <= 0) return 0;
    return (progress / duration).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'vodId': vodId,
    'name': name,
    'pic': pic,
    'remarks': remarks,
    'episodeIndex': episodeIndex,
    'progress': progress,
    'duration': duration,
    'time': time,
    'playSource': playSource,
    'mid': mid,
  };

  factory HistoryItem.fromJson(Map<String, dynamic> json) {
    return HistoryItem(
      id: asInt(json['ulog_id']),
      vodId: asInt(json['vod_id'] ?? json['ulog_rid']),
      name: asString(json['vod_name'], '未命名影片'),
      pic: cleanUrl(json['vod_pic'] ?? json['pic'] ?? json['vod_pic_thumb']),
      remarks: asString(json['vod_remarks']),
      episodeIndex: asInt(json['episode_index'] ?? json['ulog_nid']),
      progress: asInt(json['play_progress'] ?? json['ulog_point']),
      duration: asInt(json['play_duration'] ?? json['ulog_duration']),
      time: asInt(json['ulog_time'] ?? json['create_time']),
      playSource: asString(json['play_source']),
      mid: asInt(json['mid'], 1),
    );
  }

  factory HistoryItem.fromMap(Map<String, dynamic> map) {
    return HistoryItem(
      id: asInt(map['id']),
      vodId: asInt(map['vodId']),
      name: asString(map['name']),
      pic: asString(map['pic']),
      remarks: asString(map['remarks']),
      episodeIndex: asInt(map['episodeIndex']),
      progress: asInt(map['progress']),
      duration: asInt(map['duration']),
      time: asInt(map['time']),
      playSource: asString(map['playSource']),
      mid: asInt(map['mid']),
    );
  }

  static List<HistoryItem> listFrom(dynamic raw) {
    return asList(raw)
        .whereType<Map>()
        .map((item) => HistoryItem.fromJson(asMap(item)))
        .where((item) => item.vodId > 0)
        .toList(growable: false);
  }
}

/// 公告。
class NoticeItem {
  const NoticeItem({
    required this.id,
    required this.title,
    this.intro = '',
    this.content = '',
    this.time = 0,
    this.isTop = false,
  });

  final int id;
  final String title;
  final String intro;
  final String content;
  final int time;
  final bool isTop;

  factory NoticeItem.fromJson(Map<String, dynamic> json) {
    return NoticeItem(
      id: asInt(json['id']),
      title: asString(json['title'], '公告'),
      intro: asString(json['intro']),
      content: asString(json['content']),
      time: asInt(json['create_time'] ?? json['notice_time'] ?? json['time']),
      isTop: asInt(json['is_top']) == 1,
    );
  }

  static List<NoticeItem> listFrom(dynamic raw) {
    return asList(raw)
        .whereType<Map>()
        .map((item) => NoticeItem.fromJson(asMap(item)))
        .where((item) => item.id > 0)
        .toList(growable: false);
  }
}

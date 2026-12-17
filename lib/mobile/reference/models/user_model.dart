import 'package:idsfun/mobile/core/app_log.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:idsfun/mobile/reference/services/api/ssl_management.dart';
import 'package:idsfun/mobile/core/session.dart';
import 'package:idsfun/mobile/core/api/mobile_api.dart';
import 'package:idsfun/mobile/core/models/app_user.dart';

class User {
  String userId;
  String username;
  String nickname;
  final String? avatar;
  final String? qq;
  int userPoints;
  String groupId;
  int userEndTime;
  String? token;
  String? refreshToken;

  User({
    required this.userId,
    required this.username,
    required this.nickname,
    this.avatar,
    this.qq,
    this.userPoints = 0,
    this.groupId = '',
    this.userEndTime = 0,
    this.token,
    this.refreshToken,
  });

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'username': username,
    'nickname': nickname,
    'avatar': avatar,
    'qq': qq,
    'user_points': userPoints,
    'group_id': groupId,
    'user_end_time': userEndTime,
    'token': token,
    'refresh_token': refreshToken,
  };

  factory User.fromJson(Map<String, dynamic> json) {
    final avatar = json['avatar'] ?? json['user_portrait'];
    return User(
      userId: (json['user_id'] ?? json['userId'])?.toString() ?? '',
      username: (json['username'] ?? json['user_name'])?.toString() ?? '',
      nickname: (json['nickname'] ?? json['user_nick_name'])?.toString() ?? '',
      avatar: avatar is String && avatar.isNotEmpty
          ? OvoApiManager().resolveServerUrl(avatar)
          : null,
      qq: (json['qq'] ?? json['user_qq'])?.toString(),
      userPoints:
          int.tryParse(
            (json['user_points'] ?? json['points'])?.toString() ?? '',
          ) ??
          0,
      groupId: (json['group_id'] ?? json['groupId'])?.toString() ?? '',
      userEndTime:
          int.tryParse(
            (json['user_end_time'] ?? json['userEndTime'])?.toString() ?? '',
          ) ??
          0,
      token: json['token']?.toString(),
      refreshToken: (json['refreshToken'] ?? json['refresh_token'])?.toString(),
    );
  }

  bool get isLogin => userId.isNotEmpty && token != null && token!.isNotEmpty;
  int get id => int.tryParse(userId) ?? 0;
  int get points => userPoints;
  int get groupIdValue => int.tryParse(groupId) ?? 0;
  int get endTime => userEndTime;
  bool get isVip =>
      groupIdValue > 1 ||
      userEndTime > DateTime.now().millisecondsSinceEpoch ~/ 1000;
  String get displayName => nickname.trim().isNotEmpty ? nickname : username;
  String get groupLabel => isVip ? 'VIP 会员' : '普通用户';
}

class WatchHistoryItem {
  final String historyId; // 云端 ulog_id，删除历史时后端要求用它
  final int mid; // 1=视频，13=短剧
  final String videoId;
  final int episodeIndex;
  final int positionSeconds;
  final int durationSeconds;
  final String playFrom;
  final DateTime timestamp;
  final String videoTitle;
  final String videoCover;

  WatchHistoryItem({
    this.historyId = '',
    this.mid = 1,
    required this.videoId,
    required this.episodeIndex,
    required this.positionSeconds,
    this.durationSeconds = 0,
    required this.playFrom,
    required this.timestamp,
    required this.videoTitle,
    required this.videoCover,
  });

  Map<String, dynamic> toJson() => {
    'historyId': historyId,
    'mid': mid,
    'videoId': videoId,
    'episodeIndex': episodeIndex,
    'positionSeconds': positionSeconds,
    'durationSeconds': durationSeconds,
    'playFrom': playFrom,
    'timestamp': timestamp.toIso8601String(),
    'videoTitle': videoTitle,
    'videoCover': videoCover,
  };

  factory WatchHistoryItem.fromJson(Map<String, dynamic> json) =>
      WatchHistoryItem(
        historyId: (json['historyId'] ?? json['ulog_id'])?.toString() ?? '',
        mid: json['mid'] is int
            ? json['mid'] as int
            : int.tryParse(json['mid']?.toString() ?? '') ?? 1,
        videoId: json['videoId'] ?? json['vod_id']?.toString() ?? '',
        episodeIndex: json['episodeIndex'] is int
            ? json['episodeIndex'] as int
            : int.tryParse(json['episodeIndex']?.toString() ?? '') ?? 0,
        positionSeconds: json['positionSeconds'] is int
            ? json['positionSeconds'] as int
            : int.tryParse(json['positionSeconds']?.toString() ?? '') ?? 0,
        durationSeconds:
            int.tryParse(json['durationSeconds']?.toString() ?? '') ?? 0,
        playFrom: (json['playFrom'] ?? json['play_source'])?.toString() ?? '',
        timestamp:
            DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
            DateTime.now(),
        videoTitle: (json['videoTitle'] ?? json['vod_name'])?.toString() ?? '',
        videoCover: (json['videoCover'] ?? json['vod_pic'])?.toString() ?? '',
      );
}

class UserStore extends ChangeNotifier {
  static final UserStore _instance = UserStore._internal();
  factory UserStore() => _instance;
  UserStore._internal();

  static const _historyKey = "watch_history";
  static const _extendsKeyPrefix = "vod_extends_";
  static const _pendingHistorySyncKey = "pending_history_sync";

  final List<WatchHistoryItem> _watchHistory = [];
  final Set<String> _favorites = {};
  http.Client? _historySseClient;
  bool _historySseRunning = false;
  List<WatchHistoryItem> get watchHistory => List.unmodifiable(_watchHistory);
  Listenable get revision => this;

  User? get user {
    final session = Session.instance;
    if (!session.isLoggedIn) return null;
    final current = session.user!;
    return User(
      userId: current.id.toString(),
      username: current.username,
      nickname: current.nickname,
      avatar: current.avatar.isEmpty ? null : current.avatar,
      qq: current.qq,
      userPoints: current.points,
      groupId: current.groupId.toString(),
      userEndTime: current.endTime,
      token: session.token,
    );
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    if (raw == null) return;
    try {
      for (final item in jsonDecode(raw) as List) {
        if (item is Map<String, dynamic>) {
          _watchHistory.add(WatchHistoryItem.fromJson(item));
        }
      }
    } on FormatException catch (error) {
      appLog("Invalid playback history: $error");
    }
  }

  Future<void> loadUser() async {}

  void onAuthChanged() => notifyListeners();

  @override
  void notifyListeners() => super.notifyListeners();

  void initFavorites() {}

  Future<void> addWatchHistory(WatchHistoryItem item) async {
    _watchHistory.removeWhere(
      (previous) =>
          previous.videoId == item.videoId &&
          previous.mid == item.mid &&
          previous.episodeIndex == item.episodeIndex,
    );
    _watchHistory.insert(0, item);
    if (_watchHistory.length > 200) {
      _watchHistory.removeRange(200, _watchHistory.length);
    }
    final vodId = int.tryParse(item.videoId);
    if (Session.instance.isLoggedIn && vodId != null && vodId > 0) {
      unawaited(() async {
        try {
          await MobileApi.instance.addHistory(
            mid: item.mid,
            vodId: vodId,
            episodeIndex: item.episodeIndex,
            playSource: item.playFrom,
            progress: item.positionSeconds,
            duration: item.durationSeconds,
          );
        } catch (error) {
          appLog("Could not sync playback history: $error");
          await _enqueuePendingHistorySync({
            'vod_id': vodId,
            'mid': item.mid,
            'episode_index': item.episodeIndex,
            'play_source': item.playFrom,
            'play_progress': item.positionSeconds,
            'play_duration': item.durationSeconds,
            'client_ts': DateTime.now().millisecondsSinceEpoch,
          });
        }
      }());
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _historyKey,
      jsonEncode(_watchHistory.map((entry) => entry.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<void> _enqueuePendingHistorySync(Map<String, dynamic> item) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pendingHistorySyncKey);
    final list = <Map<String, dynamic>>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final e in decoded) {
            if (e is Map) list.add(Map<String, dynamic>.from(e));
          }
        }
      } catch (_) {}
    }
    list.removeWhere(
      (e) =>
          e['vod_id'] == item['vod_id'] &&
          e['mid'] == item['mid'] &&
          e['episode_index'] == item['episode_index'],
    );
    list.add(item);
    if (list.length > 200) {
      list.removeRange(0, list.length - 200);
    }
    await prefs.setString(_pendingHistorySyncKey, jsonEncode(list));
  }

  Future<void> flushPendingHistorySync() async {
    if (!Session.instance.isLoggedIn) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pendingHistorySyncKey);
    if (raw == null || raw.isEmpty) return;
    List<Map<String, dynamic>> list = [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        list = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {
      return;
    }
    if (list.isEmpty) return;
    final remaining = <Map<String, dynamic>>[];
    for (final item in list) {
      try {
        await MobileApi.instance.addHistory(
          vodId: (item['vod_id'] as num?)?.toInt() ?? 0,
          mid: (item['mid'] as num?)?.toInt() ?? 1,
          episodeIndex: (item['episode_index'] as num?)?.toInt() ?? 0,
          playSource: (item['play_source'] ?? '').toString(),
          progress: (item['play_progress'] as num?)?.toInt() ?? 0,
          duration: (item['play_duration'] as num?)?.toInt() ?? 0,
        );
      } catch (_) {
        remaining.add(item);
      }
    }
    await prefs.setString(_pendingHistorySyncKey, jsonEncode(remaining));
  }

  void stopHistorySyncStream() {
    _historySseRunning = false;
    _historySseClient?.close();
    _historySseClient = null;
  }

  Future<void> startHistorySyncStream() async {
    if (_historySseRunning) return;
    if (!Session.instance.isLoggedIn) return;
    final token = Session.instance.token;
    if (token == null || token.isEmpty) return;
    _historySseRunning = true;
    unawaited(() async {
      while (_historySseRunning) {
        try {
          final client = http.Client();
          _historySseClient = client;
          final req = http.Request(
            'GET',
            Uri.parse('${MobileApi.instance.baseUrl}/v1/user/history/stream'),
          );
          req.headers['Authorization'] = 'Bearer $token';
          req.headers['Accept'] = 'text/event-stream';
          final resp = await client.send(req);
          if (resp.statusCode != 200) {
            await Future<void>.delayed(const Duration(seconds: 5));
            continue;
          }
          await for (final line
              in resp.stream
                  .transform(utf8.decoder)
                  .transform(const LineSplitter())) {
            if (!_historySseRunning) break;
            if (line.startsWith('event: history')) {
              // next data line will trigger refresh
            }
            if (line.startsWith('data:') && line.contains('vod_id')) {
              await syncWatchHistoryFromServer();
            }
          }
        } catch (_) {
          // reconnect
        } finally {
          _historySseClient?.close();
          _historySseClient = null;
        }
        if (_historySseRunning) {
          await Future<void>.delayed(const Duration(seconds: 3));
        }
      }
    }());
  }

  Future<void> syncWatchHistoryFromServer() async {
    if (!Session.instance.isLoggedIn) return;
    try {
      final mids = <int>{1, 2, 12, 13}; // video/novel/comic/drama
      final merged = <String, WatchHistoryItem>{
        for (final item in _watchHistory)
          '${item.mid}:${item.videoId}:${item.episodeIndex}': item,
      };
      var changed = false;
      for (final mid in mids) {
        final page = await MobileApi.instance.fetchHistory(
          mid: mid,
          page: 1,
          limit: 50,
        );
        for (final h in page.items) {
          final local = WatchHistoryItem(
            mid: mid,
            videoId: h.vodId.toString(),
            episodeIndex: h.episodeIndex,
            positionSeconds: h.progress,
            durationSeconds: h.duration,
            playFrom: h.playSource,
            timestamp: DateTime.fromMillisecondsSinceEpoch(
              (h.time > 0 ? h.time : 0) * 1000,
            ),
            videoTitle: h.name,
            videoCover: h.pic,
          );
          final key = '${local.mid}:${local.videoId}:${local.episodeIndex}';
          final prev = merged[key];
          if (prev == null) {
            merged[key] = local;
            changed = true;
            continue;
          }
          // 取更远进度；时间更新也接受
          final takeServer =
              local.positionSeconds > prev.positionSeconds ||
              (local.positionSeconds == prev.positionSeconds &&
                  local.timestamp.isAfter(prev.timestamp));
          if (takeServer) {
            merged[key] = local;
            changed = true;
          }
        }
      }
      if (!changed) return;
      _watchHistory
        ..clear()
        ..addAll(merged.values);
      _watchHistory.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      if (_watchHistory.length > 200) {
        _watchHistory.removeRange(200, _watchHistory.length);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _historyKey,
        jsonEncode(_watchHistory.map((entry) => entry.toJson()).toList()),
      );
      notifyListeners();
    } catch (e) {
      appLog('syncWatchHistoryFromServer failed: $e');
    }
  }

  Future<void> loadWatchHistory() async {
    if (_watchHistory.isNotEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    if (raw == null || raw.isEmpty) return;
    final entries = jsonDecode(raw);
    if (entries is! List) return;
    final loaded = entries
        .whereType<Map>()
        .map(
          (entry) =>
              WatchHistoryItem.fromJson(Map<String, dynamic>.from(entry)),
        )
        .toList();
    final deduped = <String, WatchHistoryItem>{};
    for (final item in loaded) {
      final key = '${item.mid}:${item.videoId}:${item.episodeIndex}';
      final prev = deduped[key];
      if (prev == null || !item.timestamp.isBefore(prev.timestamp)) {
        deduped[key] = item;
      }
    }
    _watchHistory.addAll(deduped.values);
    _watchHistory.sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  Future<void> clearWatchHistory({int? mid}) async {
    _watchHistory.removeWhere((entry) => mid == null || entry.mid == mid);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _historyKey,
      jsonEncode(_watchHistory.map((entry) => entry.toJson()).toList()),
    );
  }

  Future<void> deleteLocalHistoryItem(WatchHistoryItem item) async {
    _watchHistory.removeWhere(
      (entry) => entry.videoId == item.videoId && entry.mid == item.mid,
    );
    await _saveHistory();
  }

  Future<void> saveWatchHistoryList(List<WatchHistoryItem> items) async {
    _watchHistory
      ..clear()
      ..addAll(items);
    await _saveHistory();
  }

  Future<List<Map<String, dynamic>>> fetchCloudHistory({
    int page = 1,
    int limit = 20,
    int mid = 1,
  }) async {
    final history = await MobileApi.instance.fetchHistory(
      page: page,
      limit: limit,
    );
    return history.items
        .map(
          (item) => <String, dynamic>{
            'ulog_id': item.id,
            'vod_id': item.vodId,
            'vod_name': item.name,
            'vod_pic': item.pic,
            'episode_index': item.episodeIndex,
            'play_progress': item.progress,
            'play_duration': item.duration,
            'play_source': item.playSource,
            'mid': item.mid,
          },
        )
        .toList();
  }

  Future<Map<String, dynamic>> addCloudHistoryRecord({
    required int vodId,
    required int episodeIndex,
    int mid = 1,
    String? playSource,
    int? playProgress,
    int? playDuration,
  }) async {
    await MobileApi.instance.addHistory(
      vodId: vodId,
      episodeIndex: episodeIndex,
      playSource: playSource ?? '',
      progress: playProgress ?? 0,
      duration: playDuration ?? 0,
    );
    return <String, dynamic>{};
  }

  Future<bool> deleteCloudHistoryItem(String historyId, {String? vodId}) async {
    final id = int.tryParse(historyId);
    if (id == null || id <= 0) return false;
    await MobileApi.instance.deleteHistory(id);
    _watchHistory.removeWhere(
      (item) =>
          item.historyId == historyId ||
          (vodId != null && item.videoId == vodId),
    );
    await _saveHistory();
    return true;
  }

  Future<bool> deleteAllCloudHistory({int? mid}) async {
    final history = await MobileApi.instance.fetchHistory(page: 1, limit: 500);
    for (final item in history.items.where(
      (entry) => mid == null || entry.mid == mid,
    )) {
      await MobileApi.instance.deleteHistory(item.id);
    }
    await clearWatchHistory(mid: mid);
    return true;
  }

  Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _historyKey,
      jsonEncode(_watchHistory.map((entry) => entry.toJson()).toList()),
    );
  }

  bool isFavorite(String videoId) => _favorites.contains(videoId);

  Future<void> toggleFavorite(String videoId) async {
    final id = int.tryParse(videoId);
    if (id == null || id <= 0 || !Session.instance.isLoggedIn) return;
    final wasFavorite = _favorites.contains(videoId);
    await MobileApi.instance.toggleFavorite(vodId: id, favorite: !wasFavorite);
    if (wasFavorite) {
      _favorites.remove(videoId);
    } else {
      _favorites.add(videoId);
    }
  }

  Future<bool> uploadAvatar(String path) async {
    final bytes = await File(path).readAsBytes();
    final filename = path.split(Platform.pathSeparator).last;
    await Session.instance.updateAvatar(bytes, filename);
    return true;
  }

  Future<bool> updateProfile({String? nickname, String? qq}) async {
    await Session.instance.updateProfile(nickname: nickname, qq: qq);
    return true;
  }

  Future<void> saveUser(User? user) async {
    if (user == null || user.token == null || user.token!.isEmpty) {
      await Session.instance.logout();
      return;
    }
    await Session.instance.updateUserFromLegacy(
      AppUser.fromJson(user.toJson()),
    );
  }

  Future<void> logout() => Session.instance.logout();

  // 保存扩展分类信息到本地
  static Future<void> saveExtends(int typeId, Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _extendsKeyPrefix + typeId.toString(),
      jsonEncode(data),
    );
  }

  // 获取本地扩展分类信息
  static Future<Map<String, dynamic>?> getExtends(int typeId) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_extendsKeyPrefix + typeId.toString());
    if (jsonStr != null) {
      try {
        return Map<String, dynamic>.from(jsonDecode(jsonStr));
      } catch (e) {
        return null;
      }
    }
    return null;
  }

  // 异步获取扩展分类并存储
  static Future<void> fetchAndSaveExtends(int typeId) async {
    try {
      final api = OvoApiManager();
      final res = await api.get(
        '/v1/vod_extends',
        queryParameters: {'type_id': typeId},
      );
      if (res is Map) {
        await saveExtends(typeId, Map<String, dynamic>.from(res));
      }
    } catch (e) {
      // ignor
    }
  }
}

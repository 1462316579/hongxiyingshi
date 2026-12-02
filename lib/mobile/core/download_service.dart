import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 下载任务状态。
enum DownloadStatus { pending, downloading, paused, done, failed }

/// 单个下载任务。
class DownloadTask {
  DownloadTask({
    required this.id,
    required this.vodId,
    required this.episodeIndex,
    required this.name,
    required this.url,
    required this.savePath,
    this.poster = '',
    this.status = DownloadStatus.pending,
    this.received = 0,
    this.total = 0,
    this.error,
  });

  /// 唯一 id:vodId_episodeIndex
  final String id;
  final int vodId;
  final int episodeIndex;
  final String name;
  final String url;
  final String savePath;
  final String poster;

  DownloadStatus status;
  int received;
  int total;
  String? error;

  double get progress {
    if (total <= 0) return status == DownloadStatus.done ? 1.0 : 0.0;
    return (received / total).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'vod_id': vodId,
    'episode_index': episodeIndex,
    'name': name,
    'url': url,
    'save_path': savePath,
    'poster': poster,
    'status': status.name,
    'received': received,
    'total': total,
    'error': error,
  };

  factory DownloadTask.fromJson(Map<String, dynamic> json) => DownloadTask(
    id: json['id'] as String,
    vodId: json['vod_id'] as int,
    episodeIndex: json['episode_index'] as int,
    name: json['name'] as String? ?? '',
    url: json['url'] as String? ?? '',
    savePath: json['save_path'] as String? ?? '',
    poster: json['poster'] as String? ?? '',
    status: DownloadStatus.values.firstWhere(
      (s) => s.name == json['status'],
      orElse: () => DownloadStatus.pending,
    ),
    received: (json['received'] as num?)?.toInt() ?? 0,
    total: (json['total'] as num?)?.toInt() ?? 0,
    error: json['error'] as String?,
  );
}

/// 全局下载服务:管理任务队列、进度持久化、暂停/取消。
class DownloadService extends ChangeNotifier {
  DownloadService._();
  static final DownloadService instance = DownloadService._();

  static const String _prefsKey = 'download_tasks_v1';

  final List<DownloadTask> tasks = [];
  final Map<String, CancelToken> _cancelTokens = {};
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(minutes: 30),
    ),
  );
  Future<void>? _initializing;
  String? _baseDir;

  Future<void> ensureInitialized() async {
    final initializing = _initializing;
    if (initializing != null) {
      await initializing;
      return;
    }
    final future = _initialize();
    _initializing = future;
    try {
      await future;
    } catch (_) {
      _initializing = null;
      rethrow;
    }
  }

  Future<void> _initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List;
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            final t = DownloadTask.fromJson(item);
            // 启动时把上次未完成的任务置为 paused(避免假死)
            if (t.status == DownloadStatus.downloading ||
                t.status == DownloadStatus.pending) {
              t.status = DownloadStatus.paused;
            }
            tasks.add(t);
          }
        }
      } catch (_) {}
    }
    final dir = await getApplicationDocumentsDirectory();
    _baseDir = '${dir.path}/downloads';
    await Directory(_baseDir!).create(recursive: true);
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final data = jsonEncode(tasks.map((t) => t.toJson()).toList());
    await prefs.setString(_prefsKey, data);
  }

  bool hasTask(int vodId, int episodeIndex) =>
      tasks.any((t) => t.vodId == vodId && t.episodeIndex == episodeIndex);

  DownloadTask? getTask(int vodId, int episodeIndex) {
    final id = '${vodId}_$episodeIndex';
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// 加入下载队列。
  Future<DownloadTask> enqueue({
    required int vodId,
    required int episodeIndex,
    required String name,
    required String url,
    String poster = '',
  }) async {
    await ensureInitialized();
    if (url.trim().isEmpty) {
      throw ArgumentError.value(url, 'url', 'Download URL is empty');
    }
    final id = '${vodId}_$episodeIndex';
    final existing = getTask(vodId, episodeIndex);
    if (existing != null) return existing;

    final filename = '${id}_${DateTime.now().millisecondsSinceEpoch}.mp4';
    final savePath = '$_baseDir/$filename';
    final task = DownloadTask(
      id: id,
      vodId: vodId,
      episodeIndex: episodeIndex,
      name: name,
      url: url,
      savePath: savePath,
      poster: poster,
    );
    tasks.insert(0, task);
    notifyListeners();
    await _persist();
    unawaited(start(task));
    return task;
  }

  Future<DownloadTask> enqueueReference({
    required String vodId,
    required String episode,
    required String name,
    required String url,
    required String poster,
  }) async {
    final parsedVodId = int.tryParse(vodId);
    if (parsedVodId == null || parsedVodId <= 0) {
      throw ArgumentError.value(vodId, 'vodId', 'Must be a positive integer');
    }
    final index = int.tryParse(episode);
    if (index == null || index < 0) {
      throw ArgumentError.value(
        episode,
        'episode',
        'Must be a non-negative integer',
      );
    }
    return enqueue(
      vodId: parsedVodId,
      episodeIndex: index,
      name: name,
      url: url,
      poster: poster,
    );
  }

  Future<DownloadTask> enqueueUrl({
    required String vodId,
    required String episode,
    required String name,
    required String url,
    String poster = '',
  }) async {
    final parsedVodId = int.tryParse(vodId);
    if (parsedVodId == null || parsedVodId <= 0) {
      throw ArgumentError.value(vodId, 'vodId', 'Must be a positive integer');
    }
    final episodeIndex = int.tryParse(episode) ?? 0;
    return enqueue(
      vodId: parsedVodId,
      episodeIndex: episodeIndex,
      name: '$name · $episode',
      url: url,
      poster: poster,
    );
  }

  /// 开始/恢复下载。
  Future<void> start(DownloadTask task) async {
    if (task.status == DownloadStatus.downloading) return;
    if (task.status == DownloadStatus.done) return;
    task.status = DownloadStatus.downloading;
    task.error = null;
    notifyListeners();

    final cancelToken = CancelToken();
    _cancelTokens[task.id] = cancelToken;

    try {
      await _dio.download(
        task.url,
        task.savePath,
        cancelToken: cancelToken,
        options: Options(responseType: ResponseType.stream),
        onReceiveProgress: (received, total) {
          task.received = received;
          task.total = total;
          if (received % (256 * 1024) < 8192) {
            // 每 256KB 通知一次,避免过度 setState
            notifyListeners();
          }
        },
      );
      task.status = DownloadStatus.done;
      task.error = null;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        if (task.status != DownloadStatus.paused) {
          task.status = DownloadStatus.paused;
        }
      } else {
        task.status = DownloadStatus.failed;
        task.error = e.message ?? '下载失败';
      }
    } catch (e) {
      task.status = DownloadStatus.failed;
      task.error = e.toString();
    } finally {
      _cancelTokens.remove(task.id);
      notifyListeners();
      await _persist();
    }
  }

  void pause(DownloadTask task) {
    final token = _cancelTokens[task.id];
    if (token != null && !token.isCancelled) {
      task.status = DownloadStatus.paused;
      token.cancel('paused');
      notifyListeners();
    }
  }

  Future<void> remove(DownloadTask task, {bool deleteFile = true}) async {
    pause(task);
    tasks.removeWhere((t) => t.id == task.id);
    notifyListeners();
    if (deleteFile) {
      try {
        final f = File(task.savePath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    await _persist();
  }

  Future<void> clearCompleted() async {
    final done = tasks.where((t) => t.status == DownloadStatus.done).toList();
    for (final t in done) {
      await remove(t);
    }
  }

  /// 已完成任务的本地文件是否存在。
  Future<bool> isLocalFileValid(DownloadTask task) async {
    if (task.status != DownloadStatus.done) return false;
    final f = File(task.savePath);
    return await f.exists();
  }
}

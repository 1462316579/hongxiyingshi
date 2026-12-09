import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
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
    this.vodName = '',
    this.mid = 1,
    this.contentType = 'video',
    this.status = DownloadStatus.pending,
    this.received = 0,
    this.total = 0,
    this.error,
  });

  /// 唯一 id: vodId_episodeIndex_mid
  final String id;
  final int vodId;
  final int episodeIndex;
  final String name;
  final String url;
  String savePath;
  final String poster;
  final String vodName;
  final int mid; // 1=剧集,13=短剧,12=漫画,2=小说
  final String contentType; // video/drama/comic/novel

  DownloadStatus status;
  int received;
  int total;
  String? error;

  double get progress {
    if (total <= 0) return status == DownloadStatus.done ? 1.0 : 0.0;
    return (received / total).clamp(0.0, 1.0);
  }

  String get categoryLabel {
    if (contentType == 'comic' || mid == 12) return '漫画';
    if (contentType == 'novel' || mid == 2) return '小说';
    return '视频';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'vod_id': vodId,
    'episode_index': episodeIndex,
    'name': name,
    'url': url,
    'save_path': savePath,
    'poster': poster,
    'vod_name': vodName,
    'mid': mid,
    'content_type': contentType,
    'status': status.name,
    'received': received,
    'total': total,
    'error': error,
  };

  factory DownloadTask.fromJson(Map<String, dynamic> json) => DownloadTask(
    id: json['id'] as String? ?? '',
    vodId: (json['vod_id'] as num?)?.toInt() ?? 0,
    episodeIndex: (json['episode_index'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    url: json['url'] as String? ?? '',
    savePath: json['save_path'] as String? ?? '',
    poster: json['poster'] as String? ?? '',
    vodName: json['vod_name'] as String? ?? '',
    mid: (json['mid'] as num?)?.toInt() ?? 1,
    contentType: json['content_type'] as String? ?? 'video',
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

  static const String _prefsKey = 'download_tasks_v2';

  final List<DownloadTask> tasks = [];
  final Map<String, CancelToken> _cancelTokens = {};
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(minutes: 30),
      headers: {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36',
      },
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
    final raw =
        prefs.getString(_prefsKey) ?? prefs.getString('download_tasks_v1');
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List;
        for (final item in list) {
          if (item is Map) {
            final t = DownloadTask.fromJson(Map<String, dynamic>.from(item));
            if (t.status == DownloadStatus.downloading ||
                t.status == DownloadStatus.pending) {
              t.status = DownloadStatus.paused;
            }
            tasks.add(t);
          }
        }
      } catch (_) {}
    }
    _baseDir = await _resolveBaseDir();
  }

  String _safeName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? 'download' : cleaned;
  }

  String _categoryFolder(int mid, String contentType) {
    if (contentType == 'comic' || mid == 12) return '漫画';
    if (contentType == 'novel' || mid == 2) return '小说';
    return '视频';
  }

  Future<Directory> _safeManagedDir(String path) async {
    final dir = Directory(path).absolute;
    final base = (_baseDir ?? '').trim();
    if (base.isEmpty) {
      throw StateError('Download base directory is not initialized');
    }
    final baseDir = Directory(base).absolute;
    final basePath = baseDir.path;
    final dirPath = dir.path;
    final isInside =
        dirPath == basePath ||
        dirPath.startsWith('$basePath${Platform.pathSeparator}');
    if (!isInside) {
      throw StateError(
        'Refusing to delete outside download directory: $dirPath',
      );
    }
    return dir;
  }

  Future<bool> _ensureStoragePermission() async {
    if (!Platform.isAndroid) return true;
    try {
      if (await Permission.manageExternalStorage.isGranted) return true;
      final m = await Permission.manageExternalStorage.request();
      if (m.isGranted) return true;
    } catch (_) {}
    final s = await Permission.storage.request();
    return s.isGranted;
  }

  Future<String> _resolveBaseDir() async {
    if (Platform.isAndroid) {
      await _ensureStoragePermission();
      String appName = '世界羽联';
      try {
        final info = await PackageInfo.fromPlatform();
        if (info.appName.trim().isNotEmpty) appName = info.appName;
      } catch (_) {}
      final safe = _safeName(appName);
      var root = Directory('/storage/emulated/0/Download/$safe');
      try {
        if (!await root.exists()) await root.create(recursive: true);
        final test = File('${root.path}/.write_test');
        await test.writeAsString('ok');
        await test.delete();
      } catch (_) {
        try {
          final external = await getExternalStorageDirectory();
          root = Directory(
            '${external?.path ?? '/storage/emulated/0/Download'}/$safe',
          );
          if (!await root.exists()) await root.create(recursive: true);
        } catch (_) {}
      }
      return root.path;
    }
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/downloads';
    await Directory(path).create(recursive: true);
    return path;
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final data = jsonEncode(tasks.map((t) => t.toJson()).toList());
    await prefs.setString(_prefsKey, data);
  }

  bool hasTask(int vodId, int episodeIndex) =>
      tasks.any((t) => t.vodId == vodId && t.episodeIndex == episodeIndex);

  DownloadTask? getTask(int vodId, int episodeIndex, {int? mid}) {
    for (final t in tasks) {
      if (t.vodId == vodId &&
          t.episodeIndex == episodeIndex &&
          (mid == null || t.mid == mid))
        return t;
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
    String vodName = '',
    int mid = 1,
    String contentType = 'video',
  }) async {
    await ensureInitialized();
    if (url.trim().isEmpty) {
      throw ArgumentError.value(url, 'url', 'Download URL is empty');
    }
    final id = '${vodId}_${episodeIndex}_$mid';
    final existing = tasks.where((t) => t.id == id).firstOrNull;
    if (existing != null) return existing;

    final category = _categoryFolder(mid, contentType);
    final titleFolder = _safeName(vodName.isNotEmpty ? vodName : name);
    final vodDir = Directory('${_baseDir!}/$category/$titleFolder');
    if (!await vodDir.exists()) await vodDir.create(recursive: true);

    final isM3u8 = url.toLowerCase().split('?').first.endsWith('.m3u8');
    final ext = isM3u8 ? '.ts' : _guessExt(url);
    final epName = _safeName(name.isNotEmpty ? name : '第${episodeIndex + 1}集');
    final savePath = '${vodDir.path}/$epName$ext';

    final task = DownloadTask(
      id: id,
      vodId: vodId,
      episodeIndex: episodeIndex,
      name: name,
      url: url,
      savePath: savePath,
      poster: poster,
      vodName: vodName.isNotEmpty ? vodName : name,
      mid: mid,
      contentType: contentType,
    );
    tasks.insert(0, task);
    notifyListeners();
    await _persist();
    unawaited(start(task));
    return task;
  }

  String _guessExt(String url) {
    final lower = url.toLowerCase().split('?').first;
    for (final ext in [
      '.mp4',
      '.mkv',
      '.avi',
      '.mov',
      '.flv',
      '.webm',
      '.ts',
      '.m4v',
    ]) {
      if (lower.endsWith(ext)) return ext;
    }
    return '.mp4';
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
      final isM3u8 = task.url.toLowerCase().split('?').first.endsWith('.m3u8');
      if (isM3u8) {
        await _downloadM3u8(task, cancelToken);
      } else {
        await _downloadDirect(task, cancelToken);
      }
      if (task.status != DownloadStatus.failed &&
          task.status != DownloadStatus.paused) {
        task.status = DownloadStatus.done;
        task.error = null;
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        if (task.status != DownloadStatus.paused)
          task.status = DownloadStatus.paused;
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

  Future<void> _downloadDirect(
    DownloadTask task,
    CancelToken cancelToken,
  ) async {
    await Directory(File(task.savePath).parent.path).create(recursive: true);
    await _dio.download(
      task.url,
      task.savePath,
      cancelToken: cancelToken,
      options: Options(responseType: ResponseType.stream),
      onReceiveProgress: (received, total) {
        task.received = received;
        task.total = total;
        notifyListeners();
      },
    );
  }

  Future<void> _downloadM3u8(DownloadTask task, CancelToken cancelToken) async {
    final dir = Directory(
      task.savePath.replaceAll(RegExp(r'\.[^.]+$'), '_segments'),
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    final m3u8Resp = await _dio.get<String>(
      task.url,
      cancelToken: cancelToken,
      options: Options(responseType: ResponseType.plain),
    );
    final content = m3u8Resp.data ?? '';
    final baseUri = Uri.parse(task.url);
    final tsUrls = <String>[];
    for (final line in content.split('\n')) {
      final t = line.trim();
      if (t.isEmpty || t.startsWith('#')) continue;
      final uri = baseUri.resolve(t);
      tsUrls.add(uri.toString());
    }
    if (tsUrls.isEmpty) throw StateError('未解析到m3u8分片');
    task.total = tsUrls.length;
    task.received = 0;
    notifyListeners();

    int next = 0;
    int done = 0;
    bool hasError = false;
    Future<void> worker() async {
      while (!hasError) {
        if (next >= tsUrls.length) return;
        final i = next++;
        final segUrl = tsUrls[i];
        final segName = 'seg_${i.toString().padLeft(5, '0')}.ts';
        final segPath = '${dir.path}/$segName';
        int retry = 0;
        while (true) {
          try {
            await _dio.download(segUrl, segPath, cancelToken: cancelToken);
            break;
          } catch (e) {
            if (e is DioException && CancelToken.isCancel(e)) rethrow;
            retry++;
            if (retry >= 3) {
              hasError = true;
              task.error = '分片下载失败';
              task.status = DownloadStatus.failed;
              return;
            }
            await Future.delayed(const Duration(seconds: 1));
          }
        }
        done++;
        task.received = done;
        notifyListeners();
      }
    }

    final workers = <Future<void>>[];
    for (int i = 0; i < 4 && i < tsUrls.length; i++) {
      workers.add(worker());
    }
    await Future.wait(workers);
    if (hasError || done != tsUrls.length) {
      task.status = DownloadStatus.failed;
      task.error ??= 'm3u8下载失败';
      return;
    }

    // merge
    final mergedPath = task.savePath.endsWith('.mp4')
        ? task.savePath
        : '${task.savePath}.mp4';
    final merged = File(mergedPath);
    final sink = merged.openWrite(mode: FileMode.write);
    try {
      for (int i = 0; i < tsUrls.length; i++) {
        final segPath = '${dir.path}/seg_${i.toString().padLeft(5, '0')}.ts';
        final f = File(segPath);
        if (await f.exists()) await sink.addStream(f.openRead());
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
    task.savePath = mergedPath;
    task.total = await merged.length();
    task.received = task.total;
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
        await ensureInitialized();
        final p = task.savePath.trim();
        if (p.isNotEmpty) {
          final isDir =
              await Directory(p).exists() && !await FileSystemEntity.isFile(p);
          if (isDir) {
            final d = await _safeManagedDir(p);
            if (await d.exists()) await d.delete(recursive: true);
          } else {
            final f = File(p);
            final parent = await _safeManagedDir(f.parent.path);
            if (await f.exists() && parent.path.isNotEmpty) {
              await f.delete();
            }
          }
          // also clean up possible segment dir
          final segPath = p.replaceAll(RegExp(r'\.[^.]+\$'), '_segments');
          final segDir = await _safeManagedDir(segPath);
          if (await segDir.exists()) await segDir.delete(recursive: true);
        }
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

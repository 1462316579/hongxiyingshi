import 'package:idsfun/mobile/core/app_log.dart';

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../page/download_page.dart';

/// 下载任务支持四类内容：
/// 1=剧集/视频，13=短剧，12=漫画，2=小说。
class DownloadManager extends ChangeNotifier with WidgetsBindingObserver {
  static final DownloadManager _instance = DownloadManager._internal();
  factory DownloadManager() => _instance;
  DownloadManager._internal() {
    WidgetsBinding.instance.addObserver(this);
  }

  final List<DownloadTask> _tasks = [];
  final Map<String, CancelToken> _cancelTokens = {};
  final Set<String> _autoRetrying = <String>{};
  final Map<String, int> _retryAttempts = <String, int>{};
  static const int _maxAutoRetries = 2;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resumeInterruptedDownloads();
    }
  }

  void _resumeInterruptedDownloads() {
    for (final task in List<DownloadTask>.from(_tasks)) {
      if (task.status == 'failed') {
        final err = task.error.toLowerCase();
        final transient =
            err.contains('timeout') ||
            err.contains('connection') ||
            err.contains('closed') ||
            err.contains('network') ||
            err.contains('socket') ||
            err.contains('reset') ||
            err.contains('http');
        if (transient) {
          resumeTask(task);
        }
      }
    }
  }

  List<DownloadTask> get tasks => List.unmodifiable(_tasks);

  String _taskKey(DownloadTask t) => '${t.mid}_${t.vodId}_${t.episode}';

  bool _sameTask(DownloadTask a, DownloadTask b) =>
      a.mid == b.mid && a.vodId == b.vodId && a.episode == b.episode;

  void addTask(DownloadTask task) {
    // 避免重复添加，短剧/小说/漫画与剧集 ID 可能相同，必须带上 mid。
    if (_tasks.any((t) => _sameTask(t, task))) return;
    task.status = 'downloading';
    task.error = '';
    _retryAttempts[_taskKey(task)] = 0;
    _tasks.add(task);
    notifyListeners();
    try {
      _startDownload(task);
    } catch (e) {
      task.status = 'failed';
      task.error = e.toString();
      notifyListeners();
    }
  }

  void addAndStartTask({
    required String vodId,
    required String vodName,
    required String vodPic,
    required String url,
    required String referer,
    required String episode,
    required String forceFormat,
    bool? isM3U8,
    int mid = 1,
    String contentType = 'video',
    Map<String, String>? headers,
    List<String>? assetUrls,
    String rawText = '',
  }) {
    final bool autoM3U8 =
        isM3U8 ?? url.trim().toLowerCase().split('?').first.endsWith('.m3u8');
    final task = DownloadTask(
      vodId: vodId,
      vodName: vodName,
      vodPic: vodPic,
      url: url,
      referer: referer,
      episode: episode,
      forceFormat: forceFormat,
      progress: 0,
      status: 'downloading',
      savePath: '',
      isM3U8: autoM3U8,
      totalFileSize: 0,
      mid: mid,
      contentType: contentType,
      headers: headers ?? const <String, String>{},
      assetUrls: assetUrls ?? const <String>[],
      rawText: rawText,
    );
    addTask(task);
  }

  void updateTask(DownloadTask task) {
    final idx = _tasks.indexWhere((t) => _sameTask(t, task));
    if (idx != -1) {
      _tasks[idx] = task;
      notifyListeners();
    }
  }

  void removeTask(DownloadTask task) {
    final key = _taskKey(task);
    _cancelTokens[key]?.cancel();
    _cancelTokens.remove(key);
    _autoRetrying.remove(key);
    _retryAttempts.remove(key);
    // 删除本地文件或目录
    if (task.savePath.isNotEmpty) {
      try {
        final p = task.savePath;
        final type = FileSystemEntity.typeSync(p, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          Directory(p).deleteSync(recursive: true);
        } else if (type == FileSystemEntityType.file ||
            type == FileSystemEntityType.link) {
          File(p).deleteSync();
          // 若同级目录已空则清理空目录
          final parent = Directory(File(p).parent.path);
          if (parent.existsSync()) {
            final children = parent.listSync();
            if (children.isEmpty) {
              parent.deleteSync(recursive: true);
            }
          }
        }
      } catch (e) {
        appLog('删除本地文件/目录失败: $e');
      }
    }
    _tasks.removeWhere((t) => _sameTask(t, task));
    notifyListeners();
  }

  void clear() {
    for (var t in _tasks) {
      final key = _taskKey(t);
      _cancelTokens[key]?.cancel();
    }
    _cancelTokens.clear();
    _autoRetrying.clear();
    _retryAttempts.clear();
    _tasks.clear();
    notifyListeners();
  }

  void pauseTask(DownloadTask task) {
    final key = _taskKey(task);
    _cancelTokens[key]?.cancel();
    _cancelTokens.remove(key);
    _autoRetrying.remove(key);
    _retryAttempts.remove(key);
    task.status = 'paused';
    task.speed = 0;
    task.speedSamples.clear();
    notifyListeners();
  }

  void resumeTask(DownloadTask task) {
    if (task.status == 'paused' || task.status == 'failed') {
      final resume = task.status == 'paused';
      task.status = 'downloading';
      task.error = '';
      if (!resume) {
        task.progress = 0;
        task.fileSize = 0;
        task.completedSegments = 0;
      }
      notifyListeners();
      _retryAttempts[_taskKey(task)] = 0;
      _startDownload(task, resume: resume);
    }
  }

  Future<bool> _ensureAndroidStorageAccess() async {
    if (!Platform.isAndroid) return true;
    try {
      if (await Permission.manageExternalStorage.isGranted) return true;
      final manage = await Permission.manageExternalStorage.request();
      if (manage.isGranted) return true;
    } catch (e) {
      appLog('申请所有文件访问权限失败: $e');
    }
    final legacy = await Permission.storage.request();
    return legacy.isGranted;
  }

  String _safeFolderName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? 'ovofun' : cleaned;
  }

  String _categoryFolder(DownloadTask task) {
    if (task.contentType == 'comic' || task.mid == 12) return '漫画';
    if (task.contentType == 'novel' || task.mid == 2) return '小说';
    return '视频';
  }

  Future<String> _getSaveDir() async {
    if (Platform.isAndroid) {
      final granted = await _ensureAndroidStorageAccess();
      String appName = '世界羽联';
      try {
        final info = await PackageInfo.fromPlatform();
        if (info.appName.trim().isNotEmpty) appName = info.appName;
      } catch (_) {}
      final safeName = _safeFolderName(appName);

      // 优先公共下载目录（有权限时）
      if (granted) {
        try {
          final root = Directory('/storage/emulated/0/Download/$safeName');
          if (!await root.exists()) await root.create(recursive: true);
          final test = File('${root.path}/.write_test');
          await test.writeAsString('ok');
          await test.delete();
          return root.path;
        } catch (_) {}
      }

      // 回退：应用专属外部目录（无需存储权限，Android 10+ 可用）
      try {
        final external = await getExternalStorageDirectory();
        final base = external?.path;
        if (base != null && base.isNotEmpty) {
          final root = Directory('$base/downloads');
          if (!await root.exists()) await root.create(recursive: true);
          return root.path;
        }
      } catch (_) {}

      // 最后回退：应用文档目录
      try {
        final d = await getApplicationDocumentsDirectory();
        final path = '${d.path}/ovofun_downloads';
        await Directory(path).create(recursive: true);
        return path;
      } catch (_) {}

      // 最后再尝试请求权限一次并提示
      final retried = await _ensureAndroidStorageAccess();
      if (retried) {
        final root = Directory('/storage/emulated/0/Download/$safeName');
        if (!await root.exists()) await root.create(recursive: true);
        return root.path;
      }
      throw StateError('未获得存储权限，无法写入下载目录。请在系统设置中允许存储/文件权限后重试');
    }
    final d = await getApplicationDocumentsDirectory();
    final path = '${d.path}/ovofun_downloads';
    await Directory(path).create(recursive: true);
    return path;
  }

  Map<String, String> _headers(DownloadTask task) {
    final headers = <String, String>{
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36',
      ...task.headers,
    };
    if (task.referer.isNotEmpty && !headers.containsKey('Referer')) {
      headers['Referer'] = task.referer;
    }
    return headers;
  }

  void _startDownload(DownloadTask task, {bool resume = false}) async {
    final key = _taskKey(task);
    final cancelToken = CancelToken();
    _cancelTokens[key] = cancelToken;
    final dio = Dio();
    try {
      final saveDir = await _getSaveDir();
      final category = _categoryFolder(task);
      final titleFolder = _safeFolderName(
        task.vodName.isNotEmpty ? task.vodName : task.vodId,
      );
      final vodDir = Directory('$saveDir/$category/$titleFolder');
      if (!await vodDir.exists()) {
        await vodDir.create(recursive: true);
      }
      if (task.contentType == 'comic') {
        await _downloadComic(task, dio, vodDir, cancelToken);
        return;
      }
      if (task.contentType == 'novel') {
        await _downloadNovel(task, dio, vodDir, cancelToken);
        return;
      }
      // m3u8分片下载（兼容 URL 无扩展名但实际是 m3u8 的情况）
      final looksLikeM3u8 =
          task.isM3U8 || task.url.toLowerCase().contains('.m3u8');
      if (looksLikeM3u8) {
        task.isM3U8 = true;
        final episodeDir = Directory(
          '${vodDir.path}/${_safeFolderName(task.episode)}',
        );
        if (!await episodeDir.exists()) {
          await episodeDir.create(recursive: true);
        }
        appLog('[M3U8] 下载m3u8内容: ${task.url}');
        final result = await _resolveTsUrlsWithContent(
          task.url,
          headers: _headers(task),
        );
        final tsUrls = result['tsUrls'] as List<String>;
        appLog('[M3U8] 解析到分片数: ${tsUrls.length}');
        task.totalSegments = tsUrls.length;
        task.completedSegments = 0;
        task.fileSize = 0;
        task.speed = 0;
        task.totalFileSize = 0;
        notifyListeners();
        if (tsUrls.isEmpty) {
          throw StateError('未解析到有效的 m3u8 分片');
        }
        // 预估总大小（取前几个分片的 Content-Length）
        try {
          int sampled = 0;
          int sampledBytes = 0;
          for (final u in tsUrls.take(3)) {
            try {
              final h = await dio.head(
                u,
                options: Options(headers: _headers(task)),
              );
              final len =
                  int.tryParse(h.headers['content-length']?.first ?? '') ?? 0;
              if (len > 0) {
                sampled++;
                sampledBytes += len;
              }
            } catch (_) {}
          }
          if (sampled > 0) {
            task.totalFileSize = ((sampledBytes / sampled) * tsUrls.length)
                .round();
            notifyListeners();
          }
        } catch (_) {}
        final int maxConcurrent = 8;
        int nextIndex = 0;
        int completed = 0;
        bool hasError = false;
        List<Future<void>> futures = [];
        int completedBytesBase = 0;
        int speedBaseBytes = task.fileSize;
        DateTime speedBaseTime = DateTime.now();
        DateTime lastNotify = DateTime.now();
        final inFlightBytes = <int, int>{};

        void tickSpeed({bool forceNotify = false}) {
          final now = DateTime.now();
          final speedDiffMs = now.difference(speedBaseTime).inMilliseconds;
          if (speedDiffMs >= 1000) {
            final delta = task.fileSize - speedBaseBytes;
            task.speed = (delta * 1000 / speedDiffMs).clamp(0, double.infinity);
            task.speedSamples.add(task.speed);
            if (task.speedSamples.length > 10) {
              task.speedSamples.removeAt(0);
            }
            speedBaseBytes = task.fileSize;
            speedBaseTime = now;
          }
          if (forceNotify || now.difference(lastNotify).inMilliseconds >= 500) {
            lastNotify = now;
            notifyListeners();
          }
        }

        Future<void> startNext() async {
          // HLS 长片段列表不能递归调用 startNext：await 链会随分片数
          // 线性增长，低端机可能 ANR/栈溢出/闪退。每个 worker 用循环取片。
          while (!hasError && nextIndex < tsUrls.length) {
            final i = nextIndex++;
            final url = tsUrls[i];
            final tsName = 'seg_${i.toString().padLeft(5, '0')}.ts';
            final savePath = '${episodeDir.path}/$tsName';
            appLog('[M3U8] 下载分片: $url -> $savePath');
            int retry = 0;
            while (retry < 3) {
              try {
                int lastReceived = 0;
                await dio.download(
                  url,
                  savePath,
                  options: Options(headers: _headers(task)),
                  cancelToken: cancelToken,
                  onReceiveProgress: (received, total) {
                    if (received > lastReceived) {
                      lastReceived = received;
                      inFlightBytes[i] = received;
                      final inFlightSum = inFlightBytes.values.fold<int>(
                        0,
                        (a, b) => a + b,
                      );
                      task.fileSize = completedBytesBase + inFlightSum;
                    }
                    final segProgress = (total > 0 && received >= 0)
                        ? (received / total).clamp(0.0, 1.0)
                        : 0.0;
                    task.progress = tsUrls.isEmpty
                        ? 0
                        : ((completed + segProgress) / tsUrls.length).clamp(
                            0.0,
                            0.999,
                          );
                    tickSpeed();
                  },
                );
                // 分片完成后用实际文件大小校准
                final actual = File(savePath).existsSync()
                    ? File(savePath).lengthSync()
                    : lastReceived;
                completedBytesBase += actual;
                inFlightBytes.remove(i);
                task.fileSize =
                    completedBytesBase +
                    inFlightBytes.values.fold<int>(0, (a, b) => a + b);
                break;
              } catch (e) {
                inFlightBytes.remove(i);
                task.fileSize =
                    completedBytesBase +
                    inFlightBytes.values.fold<int>(0, (a, b) => a + b);
                retry++;
                appLog('[M3U8] 分片下载失败: $url, 第$retry次, $e');
                if (retry >= 3) {
                  hasError = true;
                  task.status = 'failed';
                  task.error = '分片下载失败: ${tsUrls[i]}';
                  task.speed = 0;
                  notifyListeners();
                  return;
                }
                await Future.delayed(const Duration(seconds: 1));
              }
            }
            completed++;
            task.completedSegments = completed;
            task.progress = completed / tsUrls.length;
            tickSpeed(forceNotify: true);
          }
        }

        for (int i = 0; i < maxConcurrent && i < tsUrls.length; i++) {
          futures.add(startNext());
        }
        await Future.wait(futures);
        if (!hasError && completed == tsUrls.length) {
          // Merge TS segments into a single playable video file.
          final mergedName = _safeFolderName(
            task.episode.isNotEmpty ? task.episode : 'video',
          );
          final mergedPath = '${episodeDir.path}/$mergedName.ts';
          final mergedFile = File(mergedPath);
          final sink = mergedFile.openWrite(mode: FileMode.write);
          try {
            for (int i = 0; i < tsUrls.length; i++) {
              final segFile = File(
                '${episodeDir.path}/seg_${i.toString().padLeft(5, '0')}.ts',
              );
              if (await segFile.exists()) {
                await sink.addStream(segFile.openRead());
              }
            }
          } finally {
            await sink.flush();
            await sink.close();
          }
          try {
            for (int i = 0; i < tsUrls.length; i++) {
              final segFile = File(
                '${episodeDir.path}/seg_${i.toString().padLeft(5, '0')}.ts',
              );
              if (await segFile.exists()) await segFile.delete();
            }
            final idx = File('${episodeDir.path}/index.m3u8');
            if (await idx.exists()) await idx.delete();
          } catch (_) {}
          task.status = 'completed';
          task.progress = 1.0;
          task.speed = 0;
          task.savePath = mergedPath;
          task.totalFileSize = await mergedFile.length();
          task.fileSize = task.totalFileSize;
          notifyListeners();
        } else if (hasError) {
          task.status = 'failed';
          notifyListeners();
        }
        return;
      }
      // 普通视频下载
      final ext = task.forceFormat.isNotEmpty ? '.${task.forceFormat}' : '';
      final fileName = '${task.episode}$ext'.replaceAll(
        RegExp(r'[\\/:*?"<>|]'),
        '_',
      );
      final savePath = '${vodDir.path}/$fileName';
      task.savePath = savePath;
      File file = File(savePath);
      int downloaded = 0;
      if (resume && await file.exists()) {
        downloaded = await file.length();
      }
      if (task.totalFileSize == 0) {
        try {
          final headResp = await dio.head(
            task.url,
            options: Options(headers: _headers(task)),
          );
          final contentLength = headResp.headers['content-length']?.first;
          if (contentLength != null) {
            task.totalFileSize = int.tryParse(contentLength) ?? 0;
          }
        } catch (_) {
          task.totalFileSize = 0;
        }
        notifyListeners();
      }
      int speedBaseBytes = downloaded;
      DateTime speedBaseTime = DateTime.now();
      DateTime lastNotify = DateTime.now();
      final response = await dio.download(
        task.url,
        savePath,
        onReceiveProgress: (received, total) {
          final currentTotal = total > 0
              ? (total + downloaded)
              : task.totalFileSize;
          task.fileSize = received + downloaded;
          if (currentTotal > 0) {
            task.totalFileSize = currentTotal;
            task.progress = (task.fileSize / currentTotal).clamp(0.0, 1.0);
          } else {
            // 未知总大小：保留已下载量，进度显示为不确定前的小幅占位
            task.progress = 0;
          }

          final now = DateTime.now();
          final speedDiffMs = now.difference(speedBaseTime).inMilliseconds;
          if (speedDiffMs >= 1000) {
            final delta = task.fileSize - speedBaseBytes;
            task.speed = (delta * 1000 / speedDiffMs).clamp(0, double.infinity);
            task.speedSamples.add(task.speed);
            if (task.speedSamples.length > 10) {
              task.speedSamples.removeAt(0);
            }
            speedBaseBytes = task.fileSize;
            speedBaseTime = now;
          }

          if (now.difference(lastNotify).inMilliseconds >= 500) {
            lastNotify = now;
            notifyListeners();
          }
        },
        options: Options(
          headers: _headers(task),
          responseType: ResponseType.bytes,
          followRedirects: true,
          receiveTimeout: const Duration(minutes: 10),
        ),
        cancelToken: cancelToken,
        deleteOnError: false,
      );
      final contentType = response.headers['content-type']?.first ?? '';
      if (contentType.contains('text/html') && task.forceFormat.isNotEmpty) {
        throw StateError('下载地址返回网页而非媒体文件');
      }
      if (response.statusCode == 200 || response.statusCode == 206) {
        // 某些 m3u8 地址无 .m3u8 扩展名：如果内容是播放列表，转为分片下载
        final downloadedLen = await file.length();
        if (!task.isM3U8 &&
            downloadedLen > 0 &&
            downloadedLen < 2 * 1024 * 1024) {
          try {
            final bytes = await file.openRead(0, 256).expand((b) => b).toList();
            final head = String.fromCharCodes(bytes).trimLeft();
            if (head.startsWith('#EXTM3U')) {
              try {
                await file.delete();
              } catch (_) {}
              task.isM3U8 = true;
              task.status = 'downloading';
              task.progress = 0;
              task.fileSize = 0;
              task.totalFileSize = 0;
              task.speed = 0;
              task.error = '';
              notifyListeners();
              _startDownload(task, resume: false);
              return;
            }
          } catch (_) {}
        }
        task.progress = 1.0;
        task.fileSize = await file.length();
        task.totalFileSize = task.fileSize > 0
            ? task.fileSize
            : task.totalFileSize;
        task.speed = 0;
        task.status = 'completed';
        _retryAttempts.remove(key);
        notifyListeners();
      } else {
        throw StateError('下载失败，HTTP ${response.statusCode}');
      }
    } on DioException catch (e) {
      task.speed = 0;
      if (CancelToken.isCancel(e)) {
        task.status = 'paused';
        _retryAttempts.remove(key);
        notifyListeners();
      } else {
        final msg = e.message ?? e.toString();
        final transient = e.type != DioExceptionType.badResponse;
        final retries = _retryAttempts[key] ?? 0;
        if (transient &&
            retries < _maxAutoRetries &&
            !_autoRetrying.contains(key)) {
          _retryAttempts[key] = retries + 1;
          _autoRetrying.add(key);
          task.status = 'downloading';
          task.error = '网络中断，正在重试...';
          notifyListeners();
          await Future.delayed(const Duration(seconds: 2));
          _autoRetrying.remove(key);
          if (task.status == 'downloading' && !cancelToken.isCancelled) {
            _startDownload(task);
          }
          return;
        }
        _autoRetrying.remove(key);
        _retryAttempts.remove(key);
        task.status = 'failed';
        task.error = msg;
        notifyListeners();
      }
    } catch (e) {
      task.speed = 0;
      task.status = 'failed';
      task.error = e.toString();
      _retryAttempts.remove(key);
      notifyListeners();
    } finally {
      // 旧任务清理不能误删新任务/重试刚安装的 cancel token。
      if (identical(_cancelTokens[key], cancelToken)) {
        _cancelTokens.remove(key);
      }
    }
  }

  Future<void> _downloadComic(
    DownloadTask task,
    Dio dio,
    Directory vodDir,
    CancelToken cancelToken,
  ) async {
    final images = task.assetUrls.isNotEmpty ? task.assetUrls : [task.url];
    if (images.isEmpty || images.every((u) => u.trim().isEmpty)) {
      throw StateError('漫画章节没有可下载的图片');
    }
    final episodeDir = Directory(
      '${vodDir.path}/${_safeFolderName(task.episode)}',
    );
    if (!await episodeDir.exists()) await episodeDir.create(recursive: true);
    task.totalSegments = images.length;
    task.completedSegments = 0;
    task.progress = 0;
    final seen = <String>{};
    for (int i = 0; i < images.length; i++) {
      final url = images[i].trim();
      if (url.isEmpty || !seen.add(url)) continue;
      final ext = _imageExtension(url);
      final savePath = '${episodeDir.path}/${i.toString().padLeft(3, '0')}$ext';
      final file = File(savePath);
      if (await file.exists() && file.lengthSync() > 0) {
        task.completedSegments++;
        task.progress = task.completedSegments / images.length;
        notifyListeners();
        continue;
      }
      await dio.download(
        url,
        savePath,
        options: Options(headers: _headers(task)),
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            task.progress =
                (task.completedSegments + received / total) / images.length;
          }
          notifyListeners();
        },
      );
      task.completedSegments++;
      task.progress = task.completedSegments / images.length;
      notifyListeners();
    }
    task.progress = 1;
    task.status = 'completed';
    task.savePath = episodeDir.path;
    notifyListeners();
  }

  String _imageExtension(String url) {
    final path = Uri.tryParse(url)?.path ?? url.split('?').first;
    final name = path.split('/').last.toLowerCase();
    for (final ext in const [
      '.jpg',
      '.jpeg',
      '.png',
      '.webp',
      '.gif',
      '.bmp',
    ]) {
      if (name.endsWith(ext)) return ext;
    }
    return '.jpg';
  }

  Future<void> _downloadNovel(
    DownloadTask task,
    Dio dio,
    Directory vodDir,
    CancelToken cancelToken,
  ) async {
    String text = task.rawText.trim();
    if (text.isEmpty) {
      final response = await dio.get<String>(
        task.url,
        options: Options(
          headers: _headers(task),
          responseType: ResponseType.plain,
        ),
        cancelToken: cancelToken,
      );
      text = _stripHtml(response.data ?? '');
    } else {
      // 解析接口已返回正文时优先保存原文（不再二次请求/解析失败导致下载失败）
      text = _stripHtml(text);
    }
    final fileName = '${task.episode}.txt'.replaceAll(
      RegExp(r'[\\/:*?"<>|]'),
      '_',
    );
    final savePath = '${vodDir.path}/$fileName';
    await File(savePath).writeAsString(text);
    task.fileSize = File(savePath).lengthSync();
    task.progress = 1;
    task.status = 'completed';
    task.savePath = savePath;
    notifyListeners();
  }

  String _stripHtml(String raw) {
    var text = raw
        .replaceAll(
          RegExp(
            r'<script.*?>.*?</script>',
            caseSensitive: false,
            dotAll: true,
          ),
          '',
        )
        .replaceAll(
          RegExp(r'<style.*?>.*?</style>', caseSensitive: false, dotAll: true),
          '',
        )
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '');
    const entities = {
      '&nbsp;': ' ',
      '&amp;': '&',
      '&lt;': '<',
      '&gt;': '>',
      '&quot;': '"',
      '&#39;': "'",
    };
    entities.forEach((key, value) {
      text = text.replaceAll(key, value);
    });
    return text.trim();
  }

  // 迭代解析 m3u8，返回最终ts分片和原始内容；visited + maxDepth
  // 防止自引用/环路 master playlist 把移动端栈撑爆。
  Future<Map<String, dynamic>> _resolveTsUrlsWithContent(
    String m3u8Url, {
    required Map<String, String> headers,
  }) async {
    final dio = Dio();
    final visited = <String>{};
    var currentUrl = m3u8Url;
    const maxDepth = 8;
    final empty = <String, dynamic>{'tsUrls': <String>[], 'm3u8Content': ''};

    for (var depth = 0; depth < maxDepth; depth++) {
      final canonicalUrl =
          Uri.tryParse(currentUrl)?.removeFragment().toString() ?? currentUrl;
      if (!visited.add(canonicalUrl)) return empty;

      final response = await dio.get<String>(
        currentUrl,
        options: Options(headers: headers, responseType: ResponseType.plain),
      );
      final content = response.data ?? '';
      final lines = content.split('\n').map((l) => l.trim()).toList();
      final tsList = lines.where((l) {
        if (l.isEmpty || l.startsWith('#') || l.contains('/adjump/')) {
          return false;
        }
        final path = l.split('?').first.toLowerCase();
        // Common segment formats; also allow extensionless segment URLs.
        if (path.endsWith('.m3u8')) return false;
        return path.endsWith('.ts') ||
            path.endsWith('.m4s') ||
            path.endsWith('.mp4') ||
            !path.contains('.') ||
            path.contains('/seg') ||
            path.contains('segment');
      }).toList();
      if (tsList.isNotEmpty) {
        final tsUrls = tsList.map((ts) {
          if (ts.startsWith('http')) return ts;
          final baseUrl = currentUrl.substring(
            0,
            currentUrl.lastIndexOf('/') + 1,
          );
          return '$baseUrl$ts';
        }).toList();
        return {'tsUrls': tsUrls, 'm3u8Content': content};
      }
      final subM3u8List = lines
          .where((l) => l.isNotEmpty && l.split('?').first.endsWith('.m3u8'))
          .toList();
      if (subM3u8List.isEmpty) return empty;

      var subUrl = subM3u8List.first;
      if (!subUrl.startsWith('http')) {
        final baseUrl = currentUrl.substring(
          0,
          currentUrl.lastIndexOf('/') + 1,
        );
        subUrl = '$baseUrl$subUrl';
      }
      currentUrl = subUrl;
    }
    return empty;
  }

  /// 批量删除某个内容下所有任务及本地文件。
  void removeTasksByVodId(String vodId, {int? mid}) {
    final toRemove = _tasks
        .where((t) => t.vodId == vodId && (mid == null || t.mid == mid))
        .toList();
    for (var t in toRemove) {
      removeTask(t);
    }
    notifyListeners();
  }
}

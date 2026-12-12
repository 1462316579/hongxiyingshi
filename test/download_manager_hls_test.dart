import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idsfun/mobile/reference/services/download_manager.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

Future<void> _waitDone(DownloadManager manager) {
  final completer = Completer<void>();
  void listener() {
    if (manager.tasks.isEmpty) return;
    final status = manager.tasks.first.status;
    if (status == 'completed' || status == 'failed') {
      if (!completer.isCompleted) completer.complete();
    }
  }

  manager.addListener(listener);
  // Handle a fast completion before listener registration.
  listener();
  return completer.future.timeout(const Duration(seconds: 30)).whenComplete(() {
    manager.removeListener(listener);
  });
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late HttpServer server;
  late String origin;
  final requestedSegments = <String>{};
  var serverRequests = <String>[];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('maccms_download_test');
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    serverRequests = <String>[];
    requestedSegments.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin = 'http://${server.address.address}:${server.port}';

    server.listen((request) async {
      final path = request.uri.path;
      serverRequests.add(path);
      if (path == '/playlist.m3u8') {
        const count = 120;
        request.response.write('#EXTM3U\n');
        for (var i = 0; i < count; i++) {
          request.response.write(
            '#EXTINF:1,\nseg_${i.toString().padLeft(5, '0')}.ts\n',
          );
        }
      } else if (path == '/cycle-a.m3u8') {
        request.response.write('#EXTM3U\ncycle-b.m3u8\n');
      } else if (path == '/cycle-b.m3u8') {
        request.response.write('#EXTM3U\ncycle-a.m3u8\n');
      } else if (path.endsWith('.ts')) {
        requestedSegments.add(path);
        request.response.add(const [1, 2, 3, 4]);
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    final manager = DownloadManager();
    manager.clear();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  void addTask(String url, String episode) {
    DownloadManager().addAndStartTask(
      vodId: '1',
      vodName: 'test',
      vodPic: '',
      url: url,
      referer: '',
      episode: episode,
      forceFormat: '',
      isM3U8: true,
    );
  }

  test(
    'HLS segments are downloaded iteratively without per-segment recursion',
    () async {
      final manager = DownloadManager();
      manager.clear();
      final done = _waitDone(manager);
      addTask('$origin/playlist.m3u8', 'long');
      await done;

      expect(
        manager.tasks.single.status,
        'completed',
        reason: manager.tasks.single.error,
      );
      expect(requestedSegments.length, 120);
    },
  );

  test('cyclic m3u8 master playlists stop at visited-set protection', () async {
    final manager = DownloadManager();
    manager.clear();
    final done = _waitDone(manager);
    addTask('$origin/cycle-a.m3u8', 'cycle');
    await done;

    expect(manager.tasks.single.status, 'failed');
    expect(serverRequests.where((p) => p == '/cycle-a.m3u8').length, 1);
    expect(serverRequests.where((p) => p == '/cycle-b.m3u8').length, 1);
  });
}

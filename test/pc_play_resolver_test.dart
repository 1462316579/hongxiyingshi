import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idsfun/mobile/core/api/api_client.dart';
import 'package:idsfun/mobile/core/api/mobile_api.dart';
import 'package:idsfun/mobile/core/app_storage.dart';
import 'package:idsfun/pc/pc_play_resolver.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HttpServer server;
  late String origin;
  late Future<void> Function(HttpRequest request) handler;

  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
    await AppStorage.instance.init();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin = 'http://127.0.0.1:${server.port}';
    ApiClient.instance.setBaseUrl('$origin/api');
    handler = (request) async {
      request.response.statusCode = 404;
      await request.response.close();
    };
    server.listen((request) => handler(request));
  });

  tearDown(() => server.close(force: true));

  test('direct media keeps player headers without a parse request', () async {
    var requests = 0;
    handler = (request) async {
      requests++;
      request.response.statusCode = 500;
      await request.response.close();
    };
    final result = await PcPlayResolver(MobileApi.instance).resolve(
      rawUrl: 'https://media.example.com/a b.m3u8',
      playFromCode: 'direct',
      sourceNeedsParse: false,
      referer: 'https://example.com/',
    );
    expect(result.url, 'https://media.example.com/a%20b.m3u8');
    expect(result.headers['Referer'], 'https://example.com/');
    expect(result.headers['User-Agent'], contains('Windows NT'));
    expect(requests, 0);
  });

  test('backend parse receives the selected source code', () async {
    late Map<String, String> query;
    handler = (request) async {
      query = request.uri.queryParameters;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({'code': 200, 'msg': 'ok', 'url': '$origin/video.m3u8'}),
      );
      await request.response.close();
    };
    final result = await PcPlayResolver(MobileApi.instance).resolve(
      rawUrl: 'https://example.com/watch/1',
      playFromCode: 'cycani',
      sourceNeedsParse: true,
    );
    expect(query['from'], 'cycani');
    expect(query['url'], 'https://example.com/watch/1');
    expect(result.url, '$origin/video.m3u8');
  });

  test('custom parser is used when backend parsing fails', () async {
    var customCalled = false;
    handler = (request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/custom') {
        customCalled = true;
        request.response.write(
          jsonEncode({'code': 200, 'msg': 'ok', 'url': '$origin/video.mp4'}),
        );
      } else {
        request.response.write(
          jsonEncode({'code': 202, 'msg': 'not resolved'}),
        );
      }
      await request.response.close();
    };
    final result = await PcPlayResolver(MobileApi.instance).resolve(
      rawUrl: 'section:123',
      playFromCode: 'cycani',
      sourceNeedsParse: true,
      customParseUrl: '$origin/custom?url=',
    );
    expect(customCalled, isTrue);
    expect(result.url, '$origin/video.mp4');
  });

  test('unresolved pages are not returned to player directly', () async {
    handler = (request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'code': 202, 'msg': 'not resolved'}));
      await request.response.close();
    };
    expect(
      () => PcPlayResolver(MobileApi.instance).resolve(
        rawUrl: 'https://example.com/watch/1',
        playFromCode: 'cycani',
        sourceNeedsParse: true,
      ),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'message',
          contains('未解析到可播放媒体地址'),
        ),
      ),
    );
  });
}

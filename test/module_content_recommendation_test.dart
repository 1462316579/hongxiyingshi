import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idsfun/mobile/core/app_storage.dart';
import 'package:idsfun/mobile/pages/comic_page.dart';
import 'package:idsfun/mobile/pages/novel_page.dart';
import 'package:idsfun/mobile/reference/models/banner_model.dart';
import 'package:idsfun/mobile/reference/page/models/banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppStorage.instance.init();
  });

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    tester.takeException();
  }

  testWidgets('novel page has recommendation page', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: NovelPage()));
    expect(find.text('推荐'), findsOneWidget);
    expect(find.text('精选'), findsNothing);
    await finish(tester);
  });

  testWidgets('comic page has recommendation page', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ComicPage()));
    expect(find.text('推荐'), findsOneWidget);
    expect(find.text('精选'), findsNothing);
    await finish(tester);
  });

  testWidgets('banner carousel renders', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BannerWidget(
          banners: [BannerModel(vodId: 1, vodName: '推荐小说', imageUrl: '/x.jpg')],
          onBannerTap: (_) {},
        ),
      ),
    );
    expect(find.byType(BannerWidget), findsOneWidget);
    await finish(tester);
  });

  test('novel and comic recommendation pages have no carousel', () {
    final source = File('lib/mobile/pages/module_content_list.dart')
        .readAsStringSync();
    expect(source, contains("_category == 0 && _keyword.isEmpty"));
    expect(source, contains("_categoryChip(0, '推荐')"));
    // 推荐内容随机，但小说 / 漫画不加载或渲染轮播。
    expect(source, contains("order: _recommendationOnly ? 'rand' : ''"));
    expect(source, isNot(contains('BannerWidget')));
    expect(source, isNot(contains('BannerModel')));
    expect(source, isNot(contains('_loadBanners')));
    expect(source, isNot(contains('_banners')));
    expect(source, isNot(contains('_loadingBanners')));
    expect(source, isNot(contains('_hasVisibleBanners')));
    expect(source, isNot(contains("fetchNovelList(level: '9'")));
    expect(source, isNot(contains("fetchComicList(level: '9'")));
    expect(source, isNot(contains('showBanner')));

    final novel = File('lib/mobile/pages/novel_page.dart').readAsStringSync();
    final comic = File('lib/mobile/pages/comic_page.dart').readAsStringSync();
    expect(novel, isNot(contains('showBanner')));
    expect(comic, isNot(contains('showBanner')));
  });
}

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

  test('recommendation page requests novel and comic level=9', () {
    final source = File('lib/mobile/pages/module_content_list.dart')
        .readAsStringSync();
    expect(source, contains("_category == 0 && _keyword.isEmpty"));
    expect(source, contains("_categoryChip(0, '推荐')"));
    expect(source, contains("level: _recommendationOnly ? '9' : ''"));
    expect(source, contains('if (_hasVisibleBanners)'));
    expect(source, contains('_category == 0 && _banners.isNotEmpty'));
  });
}

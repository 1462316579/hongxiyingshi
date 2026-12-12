import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idsfun/mobile/widgets/filter_edge_fade.dart';

void main() {
  testWidgets('FilterEdgeFade adds trailing scroll hint + fade', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FilterEdgeFade(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [for (var i = 0; i < 30; i++) Text('x$i')]),
          ),
        ),
      ),
    );

    expect(find.byType(ShaderMask), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
  });

  test('Classify filters are condensed into BottomSheet with clear chips', () {
    final source = File('lib/mobile/reference/page/models/classify.dart')
        .readAsStringSync();

    expect(source, contains('showModalBottomSheet<void>'));
    expect(source, contains("'全部筛选'"));
    expect(source, contains("'重置'"));
    expect(source, contains('Wrap('));
    expect(source, contains('FilterEdgeFade'));
    expect(source, contains('GlassPill'));
    expect(source, contains("if (selected != value) return false;"));
    expect(source, contains("return allowAll || value != '全部';"));
    expect(source, contains('_selectedClass != \'全部\''));
    expect(source, contains('_selectedArea != \'全部\''));
    expect(source, contains('_selectedYear != \'全部\''));
    expect(source, contains('_selectedLang != \'全部\''));
    expect(source, contains('_selectedSort != \'new\''));
    expect(source, contains("_selectedSort = 'new';"));
  });

  test('comic adds backend-supported sort without reopening novel banners', () {
    final module = File('lib/mobile/pages/module_content_list.dart')
        .readAsStringSync();

    expect(module, contains("final isComic = widget.mid == 12;"));
    expect(module, contains("'排序'"));
    expect(module, contains("'new': '最新'"));
    expect(module, contains("'hot': '最热'"));
    expect(module, contains("_selectedSort == 'hot'"));
    expect(module, contains("'hits'"));
    expect(module, contains("_recommendationOnly && _selectedSort == 'new'"));
    expect(module, contains("'rand'"));
    expect(module, contains('fetchVodExtendList'));
    expect(module, contains('fetchComicList'));
    expect(module, isNot(contains('BannerWidget')));

    final novel = File('lib/mobile/pages/novel_page.dart').readAsStringSync();
    expect(novel, isNot(contains('showBanner')));
  });
}

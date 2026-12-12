import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idsfun/mobile/reference/models/banner_model.dart';
import 'package:idsfun/mobile/reference/page/models/banner.dart';

BannerModel _banner(int id, String name) =>
    BannerModel(vodId: id, vodName: name, imageUrl: '');

Future<void> _advanceCarousel(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 1010));
  await tester.pump(const Duration(milliseconds: 800));
}

void main() {
  testWidgets(
    'BannerWidget auto advances images + SDK pages and disposes timer',
    (tester) async {
      const sdkAdKey = ValueKey('sdk-carousel-ad');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BannerWidget(
              banners: [_banner(1, 'A'), _banner(2, 'B')],
              adWidgets: const [SizedBox(key: sdkAdKey)],
              autoScrollInterval: const Duration(milliseconds: 1000),
              height: 200,
            ),
          ),
        ),
      );

      expect(find.text('A'), findsOneWidget);
      expect(find.byKey(sdkAdKey), findsNothing);

      await _advanceCarousel(tester);
      expect(find.text('B'), findsOneWidget);

      await _advanceCarousel(tester);
      expect(find.byKey(sdkAdKey), findsOneWidget);

      await _advanceCarousel(tester);
      expect(find.text('A'), findsOneWidget);

      // Remove the carousel before its periodic timer can fire again; dispose
      // cancels it. Any leaked periodic timer would fail flutter_test.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
      tester.takeException();
    },
  );

  testWidgets('empty BannerWidget stays empty and has no periodic timer', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: BannerWidget(banners: [])));
    expect(find.byType(BannerWidget), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

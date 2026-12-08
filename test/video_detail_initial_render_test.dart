import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idsfun/mobile/core/app_storage.dart';
import 'package:idsfun/mobile/reference/page/vedios.dart';
import 'package:idsfun/mobile/reference/widgets/glass_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppStorage.instance.init();
  });

  testWidgets('video detail waits for detail before mounting content', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: VideoDetailPage(vodId: 1)));

    expect(find.byType(GlassContainer), findsNothing);
    expect(find.text('相关推荐'), findsNothing);
    expect(find.text('播放源'), findsNothing);
    expect(find.text('选集'), findsNothing);

    // The minimal test bundle has no loading.gif; ignore that unrelated image
    // error while keeping the render-ordering assertions above.
    tester.takeException();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    tester.takeException();
  });
}

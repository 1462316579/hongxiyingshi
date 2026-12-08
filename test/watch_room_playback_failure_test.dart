import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idsfun/mobile/core/app_storage.dart';
import 'package:idsfun/mobile/reference/page/watch_room_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppStorage.instance.init();
  });

  testWidgets('invalid room play URL renders only 播放失败', (tester) async {
    const badUrl =
        'http://111.170.141.203:9090/nby/m3u8/<pre>.(http://111.170.141.203:9090/nby/m3u8/getM3u8?name=jx.91by.top&time=1796766552040&url=NBY-a2481b9bb134ca5e667420fd832b450d.m3u8)';

    await tester.pumpWidget(
      const MaterialApp(
        home: WatchRoomPage(roomId: 1, roomName: '测试房间', playUrl: badUrl),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('播放失败'), findsOneWidget);
    expect(find.text(badUrl), findsNothing);
    expect(find.textContaining('<pre>'), findsNothing);
    expect(find.textContaining('Failed to open'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

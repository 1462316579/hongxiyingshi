import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idsfun/mobile/core/app_storage.dart';
import 'package:idsfun/mobile/widgets/default_avatar_image.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('DefaultAvatarImage renders runtime path, not bundled avatar', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await AppStorage.instance.init();
    AppDefaultAvatar.instance.setPath('/static/upload/avatar/default.png');

    await tester.pumpWidget(const MaterialApp(home: DefaultAvatarImage()));

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image;
    expect(provider, isA<NetworkImage>());
    expect(
      (provider as NetworkImage).url,
      endsWith('/static/upload/avatar/default.png'),
    );
    expect(provider.url, isNot(contains('touxiang')));
    expect(provider.url, isNot(contains('assets/image')));

    AppDefaultAvatar.instance.setPath('');
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
  });

  test('app no longer packages bundled touxiang avatar', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, isNot(contains('assets/image/touxiang.jpg')));
    expect(pubspec, isNot(contains('touxiang.jpg')));
  });
}

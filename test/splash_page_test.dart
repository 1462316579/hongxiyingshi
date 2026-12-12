import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'mobile launch image comes from backend custom ads, not bundled images',
    () {
      final splash = File('lib/mobile/pages/splash_page.dart')
          .readAsStringSync();

      expect(splash, isNot(contains('assets/image/launch_image.jpg')));
      expect(splash, isNot(contains('Image.asset')));
      expect(splash, isNot(contains('_minSplashDuration')));
      expect(splash, contains('CustomAdvert'));
      expect(splash, contains('customAdvertsForPosition(6'));
      expect(splash, contains('position=6'));
      expect(splash, contains('MobileApi.instance.imageUrl(ad.content)'));
      expect(splash, contains('CachedNetworkImage'));
      expect(splash, contains('reqContent'));
      expect(splash, contains('SizedBox.expand'));

      final adsManager = File('lib/mobile/reference/models/ads_model.dart')
          .readAsStringSync();
      expect(adsManager, contains('/v1/advert/config?platform=mobile'));
      expect(adsManager, contains("data['adverts']"));
      expect(adsManager, contains('CustomAdvert.fromJson'));

      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, isNot(contains('assets/image/launch_image.jpg')));
      expect(pubspec, isNot(contains('tv_launch_image')));
      expect(pubspec, isNot(contains('LaunchImage')));

      final androidSplash = File(
        'android/app/src/main/res/drawable/launch_background.xml',
      ).readAsStringSync();
      expect(androidSplash, isNot(contains('launch_image')));
      expect(androidSplash, isNot(contains('tv_launch_image')));

      final iosSplash = File('ios/Runner/Base.lproj/LaunchScreen.storyboard')
          .readAsStringSync();
      expect(iosSplash, isNot(contains('LaunchImage')));

      expect(
        File('lib/tv/app/src/main/res/drawable-nodpi/tv_launch_image.jpg')
            .existsSync(),
        isFalse,
      );
    },
  );
}

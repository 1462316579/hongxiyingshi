import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mobile bottom navigation is transparent instead of black on drama', () {
    final source = File('lib/mobile/pages/mobile_shell.dart')
        .readAsStringSync();
    final navStart = source.indexOf('final isDark =');
    final navEnd = source.indexOf('void _onItemTapped', navStart);
    expect(navStart, isNonNegative);
    expect(navEnd, greaterThan(navStart));
    final nav = source.substring(navStart, navEnd);

    expect(nav, isNot(contains('isDramaDarkNav')));
    expect(nav, isNot(contains('Colors.black')));
    expect(nav, contains('const navBg = Colors.transparent;'));
    expect(nav, contains('systemNavigationBarColor: Colors.transparent'));
    expect(nav, contains('backgroundColor: Colors.transparent'));
    expect(nav, contains('color: navBg'));
    expect(nav, contains('backgroundColor: navBg'));
    expect(nav, contains('boxShadow: const []'));
  });
}

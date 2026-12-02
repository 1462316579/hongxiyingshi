import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_config.dart';
import 'pages/mobile_shell.dart';
import 'theme/glass_theme.dart';

class MobileThemeMode extends ChangeNotifier {
  MobileThemeMode._();

  static final MobileThemeMode instance = MobileThemeMode._();
  ThemeMode _mode = ThemeMode.dark;

  ThemeMode get mode => _mode;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    _mode = preferences.getBool('mobile_light_theme') == true
        ? ThemeMode.light
        : ThemeMode.dark;
    notifyListeners();
  }

  Future<void> set(ThemeMode mode) async {
    _mode = mode;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('mobile_light_theme', mode == ThemeMode.light);
  }
}

class MobileApp extends StatefulWidget {
  const MobileApp({super.key});

  @override
  State<MobileApp> createState() => _MobileAppState();
}

class _MobileAppState extends State<MobileApp> {
  @override
  void initState() {
    super.initState();
    MobileThemeMode.instance.addListener(_onThemeChanged);
    MobileThemeMode.instance.load();
  }

  @override
  void dispose() {
    MobileThemeMode.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: GlassTheme.light,
      darkTheme: GlassTheme.dark,
      themeMode: MobileThemeMode.instance.mode,
      scrollBehavior: const _GlassScrollBehavior(),
      home: const MobileShell(),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: media.textScaler.clamp(
              minScaleFactor: 0.9,
              maxScaleFactor: 1.15,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

class _GlassScrollBehavior extends MaterialScrollBehavior {
  const _GlassScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

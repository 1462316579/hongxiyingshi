import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_config.dart';
import 'pages/splash_page.dart';
import 'widgets/liquid_glass.dart';
import 'theme/glass_theme.dart';

class MobileThemeMode extends ChangeNotifier {
  MobileThemeMode._();

  static final MobileThemeMode instance = MobileThemeMode._();
  ThemeMode _mode = ThemeMode.system;

  ThemeMode get mode => _mode;

  static const _kModeKey = 'mobile_theme_mode_v2';
  static const _kLegacyModeKey = 'mobile_theme_mode';

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    final value =
        preferences.getString(_kModeKey) ??
        preferences.getString(_kLegacyModeKey);
    // 默认跟随系统；仅当用户手动设置过才固定日间/夜间。
    switch (value) {
      case 'light':
        _mode = ThemeMode.light;
        break;
      case 'dark':
        _mode = ThemeMode.dark;
        break;
      case 'system':
      default:
        _mode = ThemeMode.system;
        break;
    }
    notifyListeners();
  }

  Future<void> set(ThemeMode mode) async {
    _mode = mode;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    switch (mode) {
      case ThemeMode.light:
        await preferences.setString(_kModeKey, 'light');
        break;
      case ThemeMode.dark:
        await preferences.setString(_kModeKey, 'dark');
        break;
      case ThemeMode.system:
        await preferences.setString(_kModeKey, 'system');
        break;
    }
    await preferences.remove(_kLegacyModeKey);
  }
}

class MobileApp extends StatefulWidget {
  const MobileApp({super.key});

  @override
  State<MobileApp> createState() => _MobileAppState();
}

class _MobileAppState extends State<MobileApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MobileThemeMode.instance.addListener(_onThemeChanged);
    MobileThemeMode.instance.load();
  }

  @override
  void didChangePlatformBrightness() {
    // When no explicit light/dark override is saved, rebuild with system brightness.
    if (mounted && MobileThemeMode.instance.mode == ThemeMode.system) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: GlassTheme.light,
      darkTheme: GlassTheme.dark,
      themeMode: MobileThemeMode.instance.mode,
      scrollBehavior: const _GlassScrollBehavior(),
      home: const SplashPage(),
      builder: (context, child) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final overlay = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: isDark
              ? Brightness.light
              : Brightness.dark,
          systemNavigationBarDividerColor: Colors.transparent,
        );
        final media = MediaQuery.of(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlay,
          child: MediaQuery(
            data: media.copyWith(
              textScaler: media.textScaler.clamp(
                minScaleFactor: 0.9,
                maxScaleFactor: 1.15,
              ),
            ),
            child: AuroraBackground(child: child ?? const SizedBox.shrink()),
          ),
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

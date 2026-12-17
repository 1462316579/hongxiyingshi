import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_config.dart';
import 'pages/splash_page.dart';
import 'reference/models/user_model.dart';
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
    final value = preferences.getString(_kModeKey);
    // 默认跟随系统；仅当用户在新版本手动设置过才固定日间/夜间。
    // 不再继承旧版默认值，避免旧版默认 light 导致无法跟随系统深色模式。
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
    if (preferences.containsKey(_kLegacyModeKey)) {
      await preferences.remove(_kLegacyModeKey);
    }
    notifyListeners();
  }

  Future<void> set(ThemeMode mode) async {
    if (_mode == mode) {
      final preferences = await SharedPreferences.getInstance();
      // 仍然确保持久化与旧 key 清理一致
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
      return;
    }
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
  Timer? _historySyncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MobileThemeMode.instance.addListener(_onThemeChanged);
    MobileThemeMode.instance.load();
    _startHistorySyncTimer();
  }

  void _startHistorySyncTimer() {
    _historySyncTimer?.cancel();
    _historySyncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(UserStore().flushPendingHistorySync());
    });
  }

  @override
  void didChangePlatformBrightness() {
    // MaterialApp(themeMode: ThemeMode.system) 已自动响应系统亮度变化；
    // 这里再 setState 会导致整棵应用额外重建一次，加重深浅色切换卡顿。
  }

  @override
  void dispose() {
    _historySyncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    MobileThemeMode.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(UserStore().flushPendingHistorySync());
      unawaited(UserStore().syncWatchHistoryFromServer());
      unawaited(UserStore().startHistorySyncStream());
      _startHistorySyncTimer();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _historySyncTimer?.cancel();
    }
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

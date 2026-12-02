import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/session.dart';
import '../reference/utils/navigation_guard.dart';
import '../reference/models/user_model.dart';
import 'settings_page.dart';
import 'theme_settings_page.dart';
import 'user_page.dart';
import 'version_manage_page.dart';
import '../core/navigation.dart';
import '../widgets/liquid_glass.dart';
import 'login_page.dart';

class ProfileSettingsPage extends StatefulWidget {
  const ProfileSettingsPage({super.key});

  @override
  State<ProfileSettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<ProfileSettingsPage> {
  String _versionName = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _versionName = info.version;
      });
    } catch (_) {}
  }

  void _clearCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await UserStore().clearWatchHistory();
      await prefs.remove('favorites');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('缓存已清除'), duration: Duration(seconds: 1)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('清除缓存失败')));
      }
    }
  }

  void _logout() async {
    if (!Session.instance.isLoggedIn) {
      await openGlassPage(context, const LoginPage());
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('退出登录'),
        content: Text('确定要退出登录吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('确定', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await Session.instance.logout();
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: SafeArea(
        child: Column(
          children: [
            // 顶部栏
            Container(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 0),
                child: Row(
                  children: [
                    SizedBox(width: 8),
                    IconButton(
                      icon: Icon(
                        Icons.arrow_back_ios,
                        color: Colors.black87,
                        size: 22,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      padding: EdgeInsets.zero,
                      constraints: BoxConstraints(),
                      splashRadius: 24,
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          '设置',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 44),
                  ],
                ),
              ),
            ),
            SizedBox(height: 12),
            // 设置项列表
            Container(
              color: Colors.white,
              child: Column(
                children: [
                  _buildSettingsItem(
                    title: '主题',
                    onTap: () {
                      context.pushSafe(
                        MaterialPageRoute(
                          builder: (_) => const ThemeSettingsPage(),
                        ),
                      );
                    },
                  ),
                  Divider(height: 1, indent: 16, color: Colors.grey.shade200),
                  _buildSettingsItem(
                    title: '账户与安全',
                    onTap: () {
                      context.pushSafe(
                        MaterialPageRoute(builder: (_) => const UserPage()),
                      );
                    },
                  ),
                  Divider(height: 1, indent: 16, color: Colors.grey.shade200),
                  _buildSettingsItem(title: '清除缓存', onTap: _clearCache),
                  Divider(height: 1, indent: 16, color: Colors.grey.shade200),
                  _buildSettingsItem(
                    title: '接口设置',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsPage()),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12),
            // 版本管理（对接 GitHub Releases）
            Container(
              color: Colors.white,
              child: _buildSettingsItem(
                title: '版本管理',
                onTap: () {
                  context.pushSafe(
                    MaterialPageRoute(
                      builder: (context) => const VersionManagePage(),
                    ),
                  );
                },
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _versionName.isNotEmpty ? _versionName : '-',
                      style: const TextStyle(fontSize: 15, color: Colors.grey),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.chevron_right,
                      color: Colors.grey,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
            Spacer(),
            // 登录或退出登录
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _logout,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Session.instance.isLoggedIn
                        ? Colors.red
                        : const Color(0xFF00B0F0),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    Session.instance.isLoggedIn ? '退出登录' : '登录 / 注册',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsItem({
    required String title,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 56,
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Text(title, style: TextStyle(fontSize: 16, color: Colors.black87)),
            Spacer(),
            ?trailing,
            if (onTap != null && trailing == null)
              Icon(Icons.chevron_right, color: Colors.grey, size: 20),
          ],
        ),
      ),
    );
  }
}

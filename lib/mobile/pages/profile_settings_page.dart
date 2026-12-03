import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../reference/utils/navigation_guard.dart';
import '../reference/models/user_model.dart';
import 'settings_page.dart';
import 'theme_settings_page.dart';
import 'user_page.dart';
import 'version_manage_page.dart';
import '../widgets/liquid_glass.dart';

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

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: SafeArea(
        child: Column(
          children: [
            // 顶部栏
            Container(
              color: Colors.transparent,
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
              color: Colors.transparent,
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
              color: Colors.transparent,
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
            const Spacer(),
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

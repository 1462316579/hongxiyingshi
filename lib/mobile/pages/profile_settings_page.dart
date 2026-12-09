import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../app.dart';
import '../reference/utils/navigation_guard.dart';
import '../widgets/liquid_glass.dart';
import 'change_password_page.dart';
import 'device_management_page.dart';
import 'user_page.dart';

class ProfileSettingsPage extends StatefulWidget {
  const ProfileSettingsPage({super.key});

  @override
  State<ProfileSettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<ProfileSettingsPage> {
  String _versionName = '';
  String _cacheSize = '计算中...';

  @override
  void initState() {
    super.initState();
    _loadVersion();
    _loadCacheSize();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => _versionName = info.version);
    } catch (_) {}
  }

  Future<int> _dirSize(Directory dir) async {
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '${bytes}B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
    if (bytes < 1024 * 1024 * 1024)
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)}MB';
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)}GB';
  }

  Future<void> _loadCacheSize() async {
    try {
      var total = 0;
      final temp = await getTemporaryDirectory();
      total += await _dirSize(temp);
      try {
        final appSupport = await getApplicationSupportDirectory();
        final cacheDir = Directory('${appSupport.path}/cache');
        if (await cacheDir.exists()) total += await _dirSize(cacheDir);
      } catch (_) {}
      // downloads are user data, not "cache" - exclude
      if (!mounted) return;
      setState(() => _cacheSize = _formatSize(total));
    } catch (_) {
      if (mounted) setState(() => _cacheSize = '0B');
    }
  }

  Future<void> _clearCache() async {
    try {
      final temp = await getTemporaryDirectory();
      if (await temp.exists()) {
        await for (final entity in temp.list(followLinks: false)) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      }
      try {
        final appSupport = await getApplicationSupportDirectory();
        final cacheDir = Directory('${appSupport.path}/cache');
        if (await cacheDir.exists()) {
          await for (final entity in cacheDir.list(followLinks: false)) {
            try {
              await entity.delete(recursive: true);
            } catch (_) {}
          }
        }
      } catch (_) {}
      // "清除缓存" only clears cache files. Keep watch history/favorites/downloads.
      await _loadCacheSize();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('缓存已清除'),
            duration: Duration(seconds: 1),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('清除缓存失败')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 0),
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  IconButton(
                    icon: Icon(
                      Icons.arrow_back_ios,
                      color: Theme.of(context).colorScheme.onSurface,
                      size: 22,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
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
                  const SizedBox(width: 44),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              color: Colors.transparent,
              child: Column(
                children: [
                  _buildSettingsItem(
                    title: '账户与安全',
                    onTap: () => context.pushSafe(
                      MaterialPageRoute(builder: (_) => const UserPage()),
                    ),
                  ),
                  Divider(
                    height: 1,
                    indent: 16,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.08),
                  ),
                  _buildSettingsItem(
                    title: '修改密码',
                    onTap: () => context.pushSafe(
                      MaterialPageRoute(
                        builder: (_) => const ChangePasswordPage(),
                      ),
                    ),
                  ),
                  Divider(
                    height: 1,
                    indent: 16,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.08),
                  ),
                  _buildSettingsItem(
                    title: '登录设备管理',
                    onTap: () => context.pushSafe(
                      MaterialPageRoute(
                        builder: (_) => const DeviceManagementPage(),
                      ),
                    ),
                  ),
                  Divider(
                    height: 1,
                    indent: 16,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.08),
                  ),
                  _buildSettingsItem(
                    title: '外观模式',
                    trailing: DropdownButtonHideUnderline(
                      child: DropdownButton<ThemeMode>(
                        value: MobileThemeMode.instance.mode,
                        isDense: true,
                        onChanged: (mode) {
                          if (mode == null) return;
                          MobileThemeMode.instance.set(mode);
                          if (mounted) setState(() {});
                        },
                        items: const [
                          DropdownMenuItem(
                            value: ThemeMode.system,
                            child: Text('跟随系统'),
                          ),
                          DropdownMenuItem(
                            value: ThemeMode.light,
                            child: Text('日间'),
                          ),
                          DropdownMenuItem(
                            value: ThemeMode.dark,
                            child: Text('夜间'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Divider(
                    height: 1,
                    indent: 16,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.08),
                  ),
                  _buildSettingsItem(
                    title: '清除缓存',
                    onTap: _clearCache,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _cacheSize,
                          style: TextStyle(
                            fontSize: 14,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: 0.6),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.chevron_right,
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.45),
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              color: Colors.transparent,
              child: _buildSettingsItem(
                title: '版本管理',
                trailing: Text(
                  _versionName.isNotEmpty ? _versionName : '-',
                  style: TextStyle(
                    fontSize: 15,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.6),
                  ),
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
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const Spacer(),
            ?trailing,
            if (onTap != null && trailing == null)
              Icon(
                Icons.chevron_right,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.45),
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}

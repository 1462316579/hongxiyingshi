import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/app_config.dart';
import '../core/app_storage.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final TextEditingController _baseUrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _baseUrl.text = ApiClient.instance.baseUrl;
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    super.dispose();
  }

  Future<void> _saveBaseUrl() async {
    if (_saving) return;
    final value = _baseUrl.text.trim();
    if (value.isEmpty) {
      showGlassMessage(context, '请输入接口地址');
      return;
    }
    setState(() => _saving = true);
    try {
      final normalized = await Session.instance.updateBaseUrl(value);
      if (!mounted) return;
      _baseUrl.text = normalized;
      showGlassMessage(context, '接口地址已保存');
    } catch (error) {
      if (!mounted) return;
      showGlassMessage(
        context,
        error.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resetBaseUrl() async {
    _baseUrl.text = AppConfig.defaultApiBase;
    await _saveBaseUrl();
  }

  Future<void> _clearImageCache() async {
    await CachedNetworkImage.evictFromCache('');
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    if (!mounted) return;
    showGlassMessage(context, '图片缓存已清理');
  }

  Future<void> _clearLocalData() async {
    final confirmed = await showGlassSheet<bool>(
      context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '清除本地数据',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '将清除登录态、接口地址和本地缓存设置。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: Theme.of(sheetContext).colorScheme.onSurface
                  .withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: GradientButton(
              label: '确认清除',
              icon: Icons.delete_outline_rounded,
              gradient: GlassPalette.warmGradient,
              onTap: () => Navigator.of(sheetContext).pop(true),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(sheetContext).pop(false),
            child: Text('取消'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await Session.instance.logout();
    await AppStorage.instance.setApiBase(AppConfig.defaultApiBase);
    ApiClient.instance.setBaseUrl(AppConfig.defaultApiBase);
    ApiClient.instance.setToken(null);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    if (!mounted) return;
    setState(() => _baseUrl.text = AppConfig.defaultApiBase);
    showGlassMessage(context, '本地数据已清除');
  }

  @override
  Widget build(BuildContext context) {
    final session = Session.instance;
    return GlassScaffold(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
        children: [
          Row(
            children: [
              GlassIconButton(
                icon: Icons.arrow_back_ios_new_rounded,
                size: 40,
                iconSize: 18,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: 12),
              Text(
                '接口与设置',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          LiquidGlass(
            radius: GlassPalette.radiusLg,
            blur: 20,
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'API 地址',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '默认指向 maccms-go APP 接口，可按部署环境修改。',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.45),
                  ),
                ),
                const SizedBox(height: 14),
                GlassTextField(
                  controller: _baseUrl,
                  hintText: AppConfig.defaultApiBase,
                  icon: Icons.link_rounded,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _saveBaseUrl(),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: GlassPill(
                        label: '恢复默认',
                        icon: Icons.restart_alt_rounded,
                        onTap: _saving ? null : _resetBaseUrl,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GlassPill(
                        label: _saving ? '保存中' : '保存地址',
                        icon: Icons.save_rounded,
                        selected: true,
                        onTap: _saving ? null : _saveBaseUrl,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          LiquidGlass(
            radius: GlassPalette.radiusLg,
            blur: 16,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                _SettingTile(
                  icon: Icons.cleaning_services_rounded,
                  label: '清理图片缓存',
                  value: '释放封面缓存',
                  onTap: _clearImageCache,
                ),
                _SettingTile(
                  icon: Icons.delete_sweep_rounded,
                  label: '清除本地数据',
                  value: '登录态与设置',
                  onTap: _clearLocalData,
                  last: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          LiquidGlass(
            radius: GlassPalette.radiusLg,
            blur: 16,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                _SettingTile(
                  icon: Icons.verified_user_outlined,
                  label: '登录状态',
                  value: session.isLoggedIn ? '已登录' : '未登录',
                ),
                _SettingTile(
                  icon: Icons.info_outline_rounded,
                  label: '客户端版本',
                  value: '1.0.0',
                ),
                _SettingTile(
                  icon: Icons.dns_outlined,
                  label: '当前接口',
                  value: session.apiBase,
                  last: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(icon, size: 19, color: GlassPalette.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Flexible(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.45),
                    ),
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.45),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (!last)
          Padding(
            padding: const EdgeInsets.only(left: 47, right: 16),
            child: Divider(
              height: 1,
              color: Colors.white.withValues(alpha: 0.06),
            ),
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../widgets/liquid_glass.dart';

class DeviceManagementPage extends StatefulWidget {
  const DeviceManagementPage({super.key});

  @override
  State<DeviceManagementPage> createState() => _DeviceManagementPageState();
}

class _DeviceManagementPageState extends State<DeviceManagementPage> {
  final _api = MobileApi.instance;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _devices = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _api.fetchLoginDevices();
      if (!mounted) return;
      setState(() {
        _devices = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _fmtTime(dynamic ts) {
    final v = ts is int ? ts : int.tryParse('$ts') ?? 0;
    if (v <= 0) return '时间未知';
    final dt = DateTime.fromMillisecondsSinceEpoch(v * 1000);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  String _maskIp(String ip) {
    final v = ip.trim();
    if (v.isEmpty) return 'IP 未知';
    final parts = v.split('.');
    if (parts.length == 4) {
      return '${parts[0]}.${parts[1]}.*.*';
    }
    // IPv6 or other: keep head, mask tail
    if (v.contains(':')) {
      final segs = v.split(':').where((e) => e.isNotEmpty).toList();
      if (segs.length >= 2) return '${segs.first}:${segs[1]}:*:*';
      return 'IP 已隐藏';
    }
    return v;
  }

  String _displayName(Map<String, dynamic> d) {
    final raw = '${d['device_name'] ?? ''}'.trim();
    final type = '${d['device_type'] ?? ''}'.trim().toLowerCase();
    if (raw.isNotEmpty && raw != '未知设备') return raw;
    switch (type) {
      case 'ios':
      case 'iphone':
      case 'ipad':
        return 'iOS 设备';
      case 'android':
        return 'Android 设备';
      case 'windows':
      case 'pc':
      case 'desktop':
        return 'Windows/桌面设备';
      case 'mac':
      case 'macos':
        return 'Mac 设备';
      case 'linux':
        return 'Linux 设备';
      case 'mobile':
        return '移动设备';
      case 'tablet':
        return '平板设备';
      default:
        return '未知设备';
    }
  }

  IconData _deviceIcon(Map<String, dynamic> d) {
    final name = _displayName(d).toLowerCase();
    final type = '${d['device_type'] ?? ''}'.toLowerCase();
    final text = '$name $type';
    if (text.contains('iphone') ||
        (text.contains('ios') && !text.contains('ipad')))
      return Icons.phone_iphone_rounded;
    if (text.contains('ipad') || text.contains('tablet') || text.contains('平板'))
      return Icons.tablet_mac_rounded;
    if (text.contains('android') ||
        text.contains('mobile') ||
        text.contains('移动') ||
        text.contains('手机'))
      return Icons.smartphone_rounded;
    if (text.contains('windows') ||
        text.contains('mac') ||
        text.contains('linux') ||
        text.contains('desktop') ||
        text.contains('桌面') ||
        text.contains('电脑'))
      return Icons.computer_rounded;
    return Icons.devices_rounded;
  }

  Future<void> _deleteDevice(Map<String, dynamic> d) async {
    final id = d['id'] is int
        ? d['id'] as int
        : int.tryParse('${d['id']}') ?? 0;
    if (id <= 0 || _busy) return;
    final name = _displayName(d);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('移除设备'),
        content: Text('将下线并移除“$name”？\n该设备需要重新登录才能继续使用。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _api.deleteLoginDevice(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已移除设备')));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('删除失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteOthers() async {
    if (_busy) return;
    final others = _devices.where((d) => d['is_current'] != true).length;
    if (others <= 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除其他设备'),
        content: Text('将下线并移除其余 $others 台设备，当前设备不受影响。确认继续？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认移除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _api.deleteOtherLoginDevices();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已移除其他设备')));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('删除失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final othersCount = _devices.where((d) => d['is_current'] != true).length;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return GlassScaffold(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.arrow_back_ios,
                      color: onSurface,
                      size: 22,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        '登录设备管理',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: (!_loading && !_busy && othersCount > 0)
                        ? _deleteOthers
                        : null,
                    child: Text(
                      '删除其他',
                      style: TextStyle(
                        color: (!_loading && !_busy && othersCount > 0)
                            ? null
                            : onSurface.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 40,
                            color: onSurface.withValues(alpha: 0.35),
                          ),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          TextButton(onPressed: _load, child: const Text('重试')),
                        ],
                      ),
                    )
                  : _devices.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.devices_other_rounded,
                            size: 44,
                            color: onSurface.withValues(alpha: 0.25),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '暂无设备记录',
                            style: TextStyle(
                              color: onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                        itemCount: _devices.length + 1,
                        separatorBuilder: (_, i) => SizedBox(
                          height: i >= _devices.length - 1 ? 14 : 10,
                        ),
                        itemBuilder: (context, index) {
                          if (index == _devices.length) {
                            return Padding(
                              padding: const EdgeInsets.only(
                                top: 4,
                                left: 4,
                                right: 4,
                              ),
                              child: Text(
                                '如发现陌生设备，请及时移除并修改密码。',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: onSurface.withValues(alpha: 0.45),
                                  height: 1.5,
                                ),
                              ),
                            );
                          }
                          final d = _devices[index];
                          final isCurrent = d['is_current'] == true;
                          final name = _displayName(d);
                          final ip = _maskIp('${d['login_ip'] ?? ''}');
                          final time = _fmtTime(
                            d['last_active_time'] ?? d['created_at'],
                          );
                          final isDark =
                              Theme.of(context).brightness == Brightness.dark;
                          final cardColor = isDark
                              ? const Color(0xCC1A1F34)
                              : Colors.white;
                          final borderColor = isCurrent
                              ? (isDark
                                    ? Colors.blue.withValues(alpha: 0.45)
                                    : Colors.blue.shade200)
                              : (isDark
                                    ? Colors.white.withValues(alpha: 0.12)
                                    : Colors.grey.shade200);
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: cardColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: isCurrent
                                        ? (isDark
                                              ? Colors.blue.withValues(
                                                  alpha: 0.18,
                                                )
                                              : Colors.blue.shade50)
                                        : (isDark
                                              ? Colors.white.withValues(
                                                  alpha: 0.06,
                                                )
                                              : const Color(0xFFF5F6FA)),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    _deviceIcon(d),
                                    color: isCurrent
                                        ? Colors.blue
                                        : onSurface.withValues(alpha: 0.5),
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                                color: onSurface,
                                              ),
                                            ),
                                          ),
                                          if (isCurrent) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: isDark
                                                    ? Colors.blue.withValues(
                                                        alpha: 0.18,
                                                      )
                                                    : Colors.blue.shade50,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                '当前设备',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.blue,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        [ip, time]
                                            .where((e) => e.isNotEmpty)
                                            .join(' · '),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: onSurface.withValues(
                                            alpha: 0.55,
                                          ),
                                          height: 1.3,
                                        ),
                                      ),
                                      if (isCurrent)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 4,
                                          ),
                                          child: Text(
                                            '当前在线 · 此设备不可移除',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.blue.withValues(
                                                alpha: 0.8,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (!isCurrent)
                                  IconButton(
                                    tooltip: '移除设备',
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      color: onSurface.withValues(alpha: 0.45),
                                      size: 22,
                                    ),
                                    onPressed: _busy
                                        ? null
                                        : () => _deleteDevice(d),
                                  )
                                else
                                  const SizedBox(width: 40, height: 40),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

/// PC 端 VPN/代理隧道检测。
///
/// 仅做本地网络接口启发式检测：命中常见 VPN/隧道接口名即认为存在风险。
/// 这是客户端防护的一部分，不能替代服务端风控。
class VpnDetector {
  VpnDetector._();

  static const List<String> _namePatterns = [
    'tun',
    'tap',
    'wg',
    'wireguard',
    'tailscale',
    'zerotier',
    'utun',
    'ppp',
    'ipsec',
    'l2tp',
    'pptp',
    'nordlynx',
    'mullvad',
    'proton',
    'clash',
    'v2ray',
    'sing-box',
    'singbox',
    'openvpn',
    'warp',
  ];

  static bool _isVpnName(String name) {
    final lower = name.toLowerCase();
    // 排除常见虚拟网桥/容器网卡，减少误报。
    if (lower.startsWith('br-') ||
        lower.startsWith('docker') ||
        lower.startsWith('veth') ||
        lower.startsWith('virbr') ||
        lower.startsWith('vboxnet') ||
        lower.startsWith('vmnet')) {
      return false;
    }
    for (final p in _namePatterns) {
      if (lower.contains(p)) return true;
    }
    return false;
  }

  static Future<bool> isVpnActive() async {
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.any,
      );
      for (final iface in interfaces) {
        if (_isVpnName(iface.name)) return true;
      }
    } catch (_) {
      // 检测失败时不误拦截，避免影响正常启动。
    }
    return false;
  }
}

/// 启动时/周期性检测 VPN，命中时覆盖全屏阻断。
class VpnGuard extends StatefulWidget {
  const VpnGuard({super.key, required this.child});

  final Widget child;

  @override
  State<VpnGuard> createState() => _VpnGuardState();
}

class _VpnGuardState extends State<VpnGuard> with WidgetsBindingObserver {
  bool _blocked = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final active = await VpnDetector.isVpnActive();
    if (!mounted) return;
    if (active != _blocked) setState(() => _blocked = active);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        if (_blocked)
          Positioned.fill(
            child: Material(
              color: const Color(0xF2111118),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.shield_outlined,
                            size: 64, color: Color(0xFFFF6B6B)),
                        const SizedBox(height: 24),
                        const Text(
                          '检测到 VPN / 网络隧道',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '为保障服务安全，请关闭 VPN、代理隧道或虚拟网络后再使用本应用。',
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.6,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: _check,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('我已关闭，重新检测'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

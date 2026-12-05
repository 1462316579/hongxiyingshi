import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

/// Best-effort VPN/proxy/tunnel detection.
class VpnDetector {
  VpnDetector._();

  static const List<String> _namePatterns = [
    'tun', 'tap', 'ppp', 'ipsec', 'l2tp', 'pptp',
    'wg', 'wireguard', 'tailscale', 'zerotier', 'utun',
    'nordlynx', 'nordvpn', 'mullvad', 'proton', 'surfshark',
    'openvpn', 'clash', 'v2ray', 'sing-box', 'singbox', 'xray',
    'warp', 'psiphon', 'shadowrocket', 'outline',
  ];

  static bool _isVpnName(String name) {
    final lower = name.toLowerCase();
    // Common non-VPN tunnel/system interfaces.
    if (lower.startsWith('br-') ||
        lower.startsWith('docker') ||
        lower.startsWith('veth') ||
        lower.startsWith('virbr') ||
        lower.startsWith('vboxnet') ||
        lower.startsWith('vmnet') ||
        lower.startsWith('lo') ||
        lower.startsWith('dummy') ||
        lower.startsWith('rmnet') ||
        lower.startsWith('wlan') ||
        lower.startsWith('eth') ||
        lower.startsWith('en') ||
        lower.startsWith('ap') ||
        lower.startsWith('ccmni') ||
        lower.startsWith('usb') ||
        lower.startsWith('rndis') ||
        lower.startsWith('sit') ||
        lower.startsWith('ip6tnl') ||
        lower.startsWith('gre') ||
        lower.startsWith('gretap') ||
        lower.startsWith('erspan') ||
        lower.startsWith('tunl')) {
      return false;
    }
    // Exact/common VPN names.
    if (lower == 'tun0' || lower == 'tun1' || lower.startsWith('ppp') || lower.startsWith('utun')) {
      return true;
    }
    for (final p in _namePatterns) {
      if (lower == p || lower.startsWith('${p}')) return true;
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
        if (_isVpnName(iface.name) && iface.addresses.isNotEmpty) return true;
      }
    } catch (_) {}
    return false;
  }
}

/// Blocks app access when VPN/proxy is detected.
class VpnGuard extends StatefulWidget {
  const VpnGuard({super.key, required this.child});
  final Widget child;

  static final ValueNotifier<bool> vpnActive = ValueNotifier<bool>(false);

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
    VpnGuard.vpnActive.value = active;
    if (!mounted) return;
    if (active != _blocked) {
      setState(() => _blocked = active);
    }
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
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.vpn_lock_rounded, color: Color(0xFFFF6B6B), size: 72),
                          const SizedBox(height: 20),
                          const Text(
                            '检测到 VPN/代理连接',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '为保障服务安全，请关闭 VPN、代理或加速器后再使用本应用。',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 14, height: 1.6),
                          ),
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: _check,
                            child: const Text('我已关闭，重新检测'),
                          ),
                        ],
                      ),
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

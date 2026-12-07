import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'app_storage.dart';

/// Best-effort VPN/proxy/tunnel detection.
class VpnDetector {
  VpnDetector._();

  static const List<String> _namePatterns = [
    'tun',
    'tap',
    'ppp',
    'ipsec',
    'l2tp',
    'pptp',
    'wg',
    'wireguard',
    'tailscale',
    'zerotier',
    'utun',
    'nordlynx',
    'nordvpn',
    'mullvad',
    'proton',
    'surfshark',
    'openvpn',
    'clash',
    'v2ray',
    'sing-box',
    'singbox',
    'xray',
    'warp',
    'psiphon',
    'shadowrocket',
    'outline',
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
    if (lower == 'tun0' ||
        lower == 'tun1' ||
        lower.startsWith('ppp') ||
        lower.startsWith('utun')) {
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
  static bool enabled =
      false; // default off, controlled by backend system_vpn_check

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
    _loadConfig();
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

  Future<void> _loadConfig() async {
    try {
      final base = AppStorage.instance.apiBase.trim();
      if (base.isEmpty) return;
      final uri = Uri.parse(
        base.endsWith('/')
            ? '${base}v1/advert/config'
            : '$base/v1/advert/config',
      );
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 4);
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode != 200) {
        client.close(force: true);
        return;
      }
      final body = await resp.transform(utf8.decoder).join();
      client.close(force: true);
      final decoded = json.decode(body);
      if (decoded is Map) {
        final data = decoded['data'];
        final map = data is Map ? data : decoded;
        final v = map['system_vpn_check'] ?? map['vpn_check'];
        final enabled = v == true || v == 1 || v == '1';
        VpnGuard.enabled = enabled;
        bool asBool(dynamic x) => x == true || x == 1 || x == '1';
        try {
          await AppStorage.instance.setParseEnabled(
            vod: asBool(map['system_vod_parse']),
            drama: asBool(map['system_drama_parse']),
            novel: asBool(map['system_novel_parse']),
            manga: asBool(map['system_manga_parse']),
          );
        } catch (_) {}
        if (!enabled && mounted && _blocked) {
          setState(() => _blocked = false);
        }
        if (enabled) {
          _check();
        }
      }
    } catch (_) {
      // default off
    }
  }

  Future<void> _check() async {
    if (!VpnGuard.enabled) {
      if (VpnGuard.vpnActive.value) VpnGuard.vpnActive.value = false;
      if (mounted && _blocked) setState(() => _blocked = false);
      return;
    }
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
          const Positioned.fill(
            child: Material(
              color: Colors.black,
              child: Center(
                child: Text(
                  '检测到VPN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

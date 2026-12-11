import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/api/mobile_api.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';

/// 扫描 TV 端登录二维码，并使用当前手机账号确认登录。
class ScanTvLoginPage extends StatefulWidget {
  const ScanTvLoginPage({super.key});

  @override
  State<ScanTvLoginPage> createState() => _ScanTvLoginPageState();
}

class _ScanTvLoginPageState extends State<ScanTvLoginPage>
    with WidgetsBindingObserver {
  final MobileScannerController _controller = MobileScannerController(
    autoStart: false,
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
  );

  bool _handling = false;
  bool _cameraGranted = false;
  bool _checkingPermission = true;
  bool _starting = false;
  bool _startRequested = false;
  bool _showScanner = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ensureCameraPermission();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_cameraGranted || _checkingPermission) return;
    switch (state) {
      case AppLifecycleState.resumed:
        if (!_handling) _startScanner();
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        _stopScanner();
        break;
    }
  }

  Future<void> _ensureCameraPermission() async {
    setState(() => _checkingPermission = true);
    var status = await Permission.camera.status;
    if (!status.isGranted) {
      status = await Permission.camera.request();
    }
    if (!mounted) return;
    final granted = status.isGranted;
    setState(() {
      _cameraGranted = granted;
      _checkingPermission = false;
      _startRequested = false;
    });
    if (granted) {
      await _startScanner();
    } else if (status.isPermanentlyDenied && mounted) {
      showGlassMessage(context, '相机权限被拒绝，请在系统设置中开启');
    }
  }

  Future<void> _startScanner() async {
    if (!_cameraGranted || _handling || _starting || _startRequested) return;
    _starting = true;
    try {
      // 给相机硬件/权限状态一个短暂缓冲，避免 genericError
      await Future<void>.delayed(const Duration(milliseconds: 180));
      if (!mounted || !_cameraGranted || _handling) return;
      try {
        await _controller.stop();
      } catch (_) {}
      if (!mounted || !_cameraGranted || _handling) return;
      await _controller.start();
      if (mounted) {
        setState(() => _startRequested = true);
      }
    } catch (_) {
      // 启动失败时重建一次扫描器组件，让底层重新初始化
      if (!mounted) return;
      try {
        await _controller.stop();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _showScanner = false;
          _startRequested = false;
        });
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (!mounted) return;
        setState(() => _showScanner = true);
        // 重建后再次尝试启动
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_handling) _startScanner();
        });
      }
    } finally {
      _starting = false;
    }
  }

  Future<void> _stopScanner() async {
    _startRequested = false;
    try {
      await _controller.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    try {
      _controller.dispose();
    } catch (_) {}
    super.dispose();
  }

  String? _parseTicket(String raw) {
    final value = raw.trim();
    final uri = Uri.tryParse(value);
    final fromQuery = uri?.queryParameters['ticket']?.trim();
    if (fromQuery != null && RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(fromQuery)) {
      return fromQuery;
    }
    if (RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(value)) return value;
    return null;
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_handling) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || raw.isEmpty) continue;
      final ticket = _parseTicket(raw);
      if (ticket == null) continue;
      if (!mounted) return;
      setState(() => _handling = true);
      await _stopScanner();
      await _confirmLogin(ticket);
      return;
    }
  }

  Future<void> _confirmLogin(String ticket) async {
    try {
      if (!Session.instance.isLoggedIn) {
        throw const FormatException('请先登录后再确认 TV 登录');
      }
      final detail = await MobileApi.instance.queryTvTicket(ticket);
      final status = detail['status']?.toString() ?? 'pending';
      if (status.isNotEmpty && status != 'pending') {
        throw FormatException('二维码已失效（$status）');
      }
      final deviceName = detail['device_name']?.toString().trim();
      final expiresIn = (detail['expires_in'] as num?)?.toInt() ?? 0;
      if (!mounted) return;
      final confirmed = await showGlassSheet<bool>(
        context,
        builder: (sheetContext) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '确认 TV 登录',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: GlassPalette.ink,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '是否允许「${deviceName == null || deviceName.isEmpty ? 'TV 设备' : deviceName}」使用当前账号登录？',
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.65,
                color: GlassPalette.inkSoft,
              ),
            ),
            if (expiresIn > 0) ...[
              const SizedBox(height: 8),
              Text(
                '二维码剩余有效期：$expiresIn 秒',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: GlassPalette.inkFaint,
                ),
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: GradientButton(
                label: '确认登录',
                icon: Icons.verified_user_rounded,
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(false),
                child: const Text('取消'),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true) {
        await _resetScanner();
        return;
      }
      await MobileApi.instance.confirmTvTicket(ticket);
      if (!mounted) return;
      showGlassMessage(context, 'TV 登录已确认');
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      showGlassMessage(
        context,
        '确认失败：${error.toString().replaceFirst('Exception: ', '').replaceFirst('FormatException: ', '')}',
      );
      await _resetScanner();
    }
  }

  Future<void> _pickImageAndScan() async {
    if (_handling) return;
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );
      if (image == null) return;
      await _stopScanner();
      if (!mounted) return;
      setState(() => _handling = false);

      final capture = await _controller.analyzeImage(image.path);
      if (!mounted) return;
      final hasCode =
          capture != null &&
          capture.barcodes.any((b) => (b.rawValue ?? '').isNotEmpty);
      if (!hasCode) {
        showGlassMessage(context, '未识别到二维码');
        await _resetScanner();
      } else {
        // 兼容不同版本：有的版本会触发 onDetect，有的仅返回结果
        await _onDetect(capture);
      }
    } catch (error) {
      if (mounted) {
        showGlassMessage(
          context,
          '图片扫码失败：${error.toString().replaceFirst('Exception: ', '')}',
        );
      }
      await _resetScanner();
    }
  }

  Future<void> _resetScanner() async {
    if (!mounted) return;
    setState(() {
      _handling = false;
      _startRequested = false;
    });
    await _startScanner();
  }

  Future<void> _retryCamera() async {
    _handling = false;
    _startRequested = false;
    await _stopScanner();
    if (mounted) {
      setState(() => _showScanner = false);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
      setState(() => _showScanner = true);
    }
    await _ensureCameraPermission();
  }

  @override
  Widget build(BuildContext context) {
    final supported = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    return Scaffold(
      backgroundColor: Colors.black,
      body: supported ? _buildScanner() : _buildUnsupported(),
    );
  }

  Widget _buildScanner() {
    if (_checkingPermission) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }
    if (!_cameraGranted) {
      return _CameraPermissionView(onRetry: _ensureCameraPermission);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_showScanner)
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) {
              return _CameraError(error: error, onRetry: _retryCamera);
            },
          )
        else
          const ColoredBox(color: Colors.black),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x33000000), Color(0x00000000), Color(0x99000000)],
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Row(
                children: [
                  GlassIconButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    size: 40,
                    iconSize: 18,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'TV 扫码登录',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  GlassIconButton(
                    icon: Icons.photo_library_outlined,
                    size: 40,
                    iconSize: 19,
                    onTap: _pickImageAndScan,
                  ),
                ],
              ),
            ),
          ),
        ),
        Center(
          child: IgnorePointer(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: GlassPalette.accent.withValues(alpha: 0.9),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: GlassPalette.accent.withValues(alpha: 0.16),
                    blurRadius: 28,
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 80,
          child: Text(
            '将 TV 端登录二维码放入框内自动识别',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 13,
            ),
          ),
        ),
        if (_handling)
          ColoredBox(
            color: Colors.black.withValues(alpha: 0.45),
            child: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(strokeWidth: 2.4),
                  SizedBox(height: 14),
                  Text('正在校验二维码', style: TextStyle(color: Colors.white)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildUnsupported() {
    return const Center(
      child: Text('当前设备不支持相机扫码', style: TextStyle(color: GlassPalette.inkSoft)),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError({required this.error, this.onRetry});

  final MobileScannerException error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: GlassPalette.bgMid,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_rounded,
                size: 42,
                color: GlassPalette.pink,
              ),
              const SizedBox(height: 16),
              Text(
                '相机启动失败：${error.errorCode.name}\n${error.errorDetails?.message ?? '请检查系统相机权限后重试'}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.7,
                  color: GlassPalette.inkSoft,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (onRetry != null)
                    TextButton(onPressed: onRetry, child: const Text('重试')),
                  TextButton(
                    onPressed: () => openAppSettings(),
                    child: const Text('去设置'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CameraPermissionView extends StatelessWidget {
  const _CameraPermissionView({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: GlassPalette.bgMid,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.photo_camera_outlined,
                size: 42,
                color: GlassPalette.pink,
              ),
              const SizedBox(height: 16),
              const Text(
                '未授予相机权限，无法扫码',
                style: TextStyle(fontSize: 13, color: GlassPalette.inkSoft),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(onPressed: onRetry, child: const Text('重试')),
                  TextButton(
                    onPressed: () => openAppSettings(),
                    child: const Text('去设置'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

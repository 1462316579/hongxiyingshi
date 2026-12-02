import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api/api_client.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';

/// 头像编辑页:选择图片 → 裁剪为 1:1 → 上传 → 刷新 Session。
class AvatarCropPage extends StatefulWidget {
  const AvatarCropPage({super.key});

  @override
  State<AvatarCropPage> createState() => _AvatarCropPageState();
}

class _AvatarCropPageState extends State<AvatarCropPage> {
  final _picker = ImagePicker();
  File? _cropped;
  bool _uploading = false;
  String? _error;

  Future<void> _pickAndCrop(ImageSource source) async {
    setState(() => _error = null);
    try {
      final x = await _picker.pickImage(
        source: source,
        maxWidth: 2048,
        imageQuality: 90,
      );
      if (x == null) return;

      final cropped = await ImageCropper().cropImage(
        sourcePath: x.path,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        compressQuality: 90,
        maxWidth: 512,
        maxHeight: 512,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: '裁剪头像',
            toolbarColor: const Color(0xFF0A1024),
            toolbarWidgetColor: Colors.white,
            backgroundColor: const Color(0xFF050812),
            activeControlsWidgetColor: GlassPalette.accent,
            initAspectRatio: CropAspectRatioPreset.square,
            lockAspectRatio: true,
          ),
          IOSUiSettings(
            title: '裁剪头像',
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
          ),
        ],
      );
      if (cropped == null) return;
      setState(() => _cropped = File(cropped.path));
    } catch (e) {
      setState(() => _error = '选择/裁剪失败: $e');
    }
  }

  Future<void> _upload() async {
    final file = _cropped;
    if (file == null || _uploading) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final bytes = await file.readAsBytes();
      final filename = file.uri.pathSegments.isEmpty
          ? 'avatar.jpg'
          : file.uri.pathSegments.last;
      await Session.instance.updateAvatar(bytes, filename);
      if (!mounted) return;
      showGlassMessage(context, '头像已更新');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _error = e is ApiException ? e.message : '上传失败: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Session.instance.user;
    final currentAvatar = user?.avatar ?? '';

    return GlassScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlassIconButton(
              icon: Icons.arrow_back_ios_new_rounded,
              size: 40,
              iconSize: 18,
              onTap: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(height: 24),
            const Text(
              '编辑头像',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: GlassPalette.ink,
              ),
            ),
            const SizedBox(height: 28),
            Center(
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: GlassPalette.accent.withValues(alpha: 0.5),
                    width: 2,
                  ),
                  gradient: GlassPalette.primaryGradient,
                ),
                clipBehavior: Clip.antiAlias,
                child: _cropped != null
                    ? Image.file(_cropped!, fit: BoxFit.cover)
                    : currentAvatar.isNotEmpty
                        ? Image.network(
                            currentAvatar,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.person_rounded,
                              size: 64,
                              color: Color(0xFF00131A),
                            ),
                          )
                        : const Icon(
                            Icons.person_rounded,
                            size: 64,
                            color: Color(0xFF00131A),
                          ),
              ),
            ),
            const SizedBox(height: 32),
            Row(
              children: [
                Expanded(
                  child: GradientButton(
                    label: '相册',
                    icon: Icons.photo_library_outlined,
                    expand: true,
                    onTap: () => _pickAndCrop(ImageSource.gallery),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GradientButton(
                    label: '拍照',
                    icon: Icons.photo_camera_outlined,
                    expand: true,
                    gradient: GlassPalette.warmGradient,
                    onTap: () => _pickAndCrop(ImageSource.camera),
                  ),
                ),
              ],
            ),
            if (_cropped != null) ...[
              const SizedBox(height: 18),
              GradientButton(
                label: '上传头像',
                icon: Icons.cloud_upload_outlined,
                loading: _uploading,
                onTap: _upload,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 12,
                  color: GlassPalette.pink,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

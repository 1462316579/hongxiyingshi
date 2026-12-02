import 'package:flutter/material.dart';
import 'package:idsfun/mobile/reference/generated/build_config.dart';

/// Renders a custom PNG icon supplied by the authorization center when present,
/// otherwise falls back to the built-in Lucide/Material icon.
class CustomIcons {
  const CustomIcons._();

  static Widget icon(
    String key,
    IconData fallback, {
    double size = 24,
    Color? color,
  }) {
    final asset = BuildConfig.customIcons[key];
    if (asset != null && asset.isNotEmpty) {
      return ImageIcon(
        AssetImage(asset),
        size: size,
        color: color,
      );
    }
    return Icon(fallback, size: size, color: color);
  }

  static Widget loading(String key, {double size = 42}) {
    final asset = BuildConfig.customIcons[key];
    if (asset != null && asset.isNotEmpty) {
      return Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
  }
}

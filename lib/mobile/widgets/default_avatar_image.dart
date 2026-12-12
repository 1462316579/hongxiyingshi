import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';

/// Runtime-configured default avatar. No avatar image is bundled in the app.
class AppDefaultAvatar {
  AppDefaultAvatar._();

  static final AppDefaultAvatar instance = AppDefaultAvatar._();

  final ValueNotifier<String> listenable = ValueNotifier<String>('');

  Future<void>? _refreshFuture;

  String get path => listenable.value.trim();

  void setPath(String? path) {
    listenable.value = (path ?? '').trim();
  }

  Future<void> refresh({bool force = false}) {
    final inFlight = _refreshFuture;
    if (inFlight != null) return inFlight;
    _refreshFuture = _refresh().whenComplete(() => _refreshFuture = null);
    return _refreshFuture!;
  }

  Future<void> _refresh() async {
    try {
      final reg = await MobileApi.instance.fetchRegisterConfig();
      setPath(
        (reg['portrait'] ?? reg['default_portrait'] ?? reg['portrait_path'])
            ?.toString(),
      );
    } catch (_) {
      // Keep the last known runtime avatar if config cannot be refreshed.
    }
  }
}

class DefaultAvatarImage extends StatelessWidget {
  const DefaultAvatarImage({super.key, this.fit = BoxFit.cover});

  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppDefaultAvatar.instance.listenable,
      builder: (context, rawPath, _) {
        final path = rawPath.trim();
        if (path.isEmpty) return const _AvatarPlaceholder();

        final url = MobileApi.instance.imageUrl(path);
        if (url.isEmpty) return const _AvatarPlaceholder();

        return Image.network(
          url,
          key: ValueKey(url),
          fit: fit,
          errorBuilder: (_, _, _) => const _AvatarPlaceholder(),
        );
      },
    );
  }
}

class _AvatarPlaceholder extends StatelessWidget {
  const _AvatarPlaceholder();

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF252A45), Color(0xFF4C3A68)],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.person_outline_rounded,
          color: onSurface.withValues(alpha: 0.42),
        ),
      ),
    );
  }
}

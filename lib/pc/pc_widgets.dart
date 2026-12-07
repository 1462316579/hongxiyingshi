import 'package:flutter/material.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/models/video.dart';
import '../mobile/core/session.dart';
import 'pc_theme.dart';

/// 网络图片：自动补齐后端相对地址并走 `/v1/image` 代理，失败时降级占位。
class PcNetworkImage extends StatelessWidget {
  const PcNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.alignment = Alignment.center,
    this.fallbackIcon = Icons.movie_rounded,
  });

  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Alignment alignment;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final raw = url.trim();
    final resolved = raw.isEmpty ? '' : MobileApi.instance.imageUrl(raw);
    if (resolved.isEmpty) {
      return PcImageFallback(icon: fallbackIcon, width: width, height: height);
    }
    return Image.network(
      resolved,
      fit: fit,
      width: width,
      height: height,
      alignment: alignment,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) =>
          PcImageFallback(icon: fallbackIcon, width: width, height: height),
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return PcImageFallback(
          icon: fallbackIcon,
          width: width,
          height: height,
          showProgress: true,
        );
      },
    );
  }
}

class PcImageFallback extends StatelessWidget {
  const PcImageFallback({
    super.key,
    this.icon = Icons.movie_rounded,
    this.width,
    this.height,
    this.showProgress = false,
  });

  final IconData icon;
  final double? width;
  final double? height;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [PcColors.surface, PcColors.surfaceHover],
        ),
      ),
      child: Center(
        child: showProgress
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icon, color: PcColors.textFaint, size: 32),
      ),
    );
  }
}

/// PC 用户头像：与移动端一致（头像 > QQ头像 > 本地默认头像）。
class PcUserAvatar extends StatelessWidget {
  const PcUserAvatar({super.key, this.size = 32, this.onTap});

  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final user = Session.instance.user;
    final radius = size / 2;
    Widget image;
    final avatar = (user?.avatar ?? '').trim();
    final qq = (user?.qq ?? '').trim();
    if (avatar.isNotEmpty) {
      image = Image.network(
        avatar,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) =>
            Image.asset('assets/image/touxiang.jpg', fit: BoxFit.cover),
      );
    } else if (qq.isNotEmpty) {
      image = Image.network(
        'https://q1.qlogo.cn/g?b=qq&nk=$qq&s=100',
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) =>
            Image.asset('assets/image/touxiang.jpg', fit: BoxFit.cover),
      );
    } else {
      image = Image.asset('assets/image/touxiang.jpg', fit: BoxFit.cover);
    }

    final avatarWidget = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: PcColors.line, width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: image,
      ),
    );
    if (onTap == null) return avatarWidget;
    return GestureDetector(onTap: onTap, child: avatarWidget);
  }
}

/// 标准竖版海报卡片：悬浮放大 + 阴影加深 + 播放按钮，底部标题/副标题。
class PcPosterCard extends StatefulWidget {
  const PcPosterCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onPlay,
    this.title,
    this.subtitle,
    this.badge,
    this.posterAspectRatio = 2 / 3,
  });

  final VideoItem item;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final String? title;
  final String? subtitle;
  final String? badge;
  final double posterAspectRatio;

  @override
  State<PcPosterCard> createState() => _PcPosterCardState();
}

class _PcPosterCardState extends State<PcPosterCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final title = widget.title ?? item.name;
    final subtitle = widget.subtitle ?? _defaultSubtitle(item);
    final badge =
        widget.badge ?? (item.remarks.isNotEmpty ? item.remarks : null);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hover ? 1.045 : 1.0,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: EdgeInsets.all(_hover ? 0 : 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: widget.posterAspectRatio,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: _hover
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.5),
                                blurRadius: 24,
                                offset: const Offset(0, 12),
                              ),
                            ]
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 12,
                                offset: const Offset(0, 6),
                              ),
                            ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PcNetworkImage(url: item.pic),
                          Positioned.fill(
                            child: AnimatedOpacity(
                              opacity: _hover ? 1 : 0,
                              duration: const Duration(milliseconds: 160),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.55),
                                    ],
                                  ),
                                ),
                                child: Center(
                                  child: _PlayButton(
                                    onTap: widget.onPlay ?? widget.onTap,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (badge != null && badge.trim().isNotEmpty)
                            Positioned(
                              top: 8,
                              right: 8,
                              child: _Badge(text: badge.trim()),
                            ),
                          if (item.score > 0)
                            Positioned(
                              top: 8,
                              left: 8,
                              child: _Badge(
                                text: item.score.toStringAsFixed(1),
                                color: PcColors.amber,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title.isNotEmpty ? title : '未命名',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: PcColors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: PcColors.textFaint,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _defaultSubtitle(VideoItem item) {
    final parts = <String>[
      if (item.year.isNotEmpty) item.year,
      if (item.area.isNotEmpty) item.area,
      if (item.lang.isNotEmpty) item.lang,
    ];
    if (parts.isEmpty) return '影视';
    return parts.join(' · ');
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: PcColors.text.withValues(alpha: 0.95),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 16,
            ),
          ],
        ),
        child: const Icon(
          Icons.play_arrow_rounded,
          color: Color(0xFF0A0B0F),
          size: 30,
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, this.color = PcColors.text});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 区块标题：左侧标题，右侧动作（如“换一换”）。
class PcSectionHeader extends StatelessWidget {
  const PcSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.icon,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 22, color: PcColors.accent),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: PcColors.text,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (actionLabel != null)
          TextButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(actionLabel!),
          ),
      ],
    );
  }
}

/// 状态视图：加载 / 空 / 错误重试。
class PcStatusView extends StatelessWidget {
  const PcStatusView({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.onRetry,
    this.retryLabel = '重试',
  });

  final String message;
  final IconData icon;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: PcColors.textFaint),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: PcColors.textSoft, fontSize: 14.5),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(retryLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 卡片网格（响应式 3-6 列）。
class PcCardGrid extends StatelessWidget {
  const PcCardGrid({
    super.key,
    required this.items,
    required this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
    this.maxCrossAxisExtent = 260,
    this.spacing = 20,
    this.shrinkWrap = false,
    this.physics,
    this.onPlay,
  });

  final List<VideoItem> items;
  final void Function(VideoItem item) onTap;
  final void Function(VideoItem item)? onPlay;
  final EdgeInsetsGeometry padding;
  final double maxCrossAxisExtent;
  final double spacing;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: padding,
      shrinkWrap: shrinkWrap,
      physics: physics,
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: maxCrossAxisExtent,
        mainAxisSpacing: spacing,
        crossAxisSpacing: spacing,
        childAspectRatio: 0.56,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return PcPosterCard(
          item: item,
          onTap: () => onTap(item),
          onPlay: onPlay == null ? null : () => onPlay!(item),
        );
      },
    );
  }
}

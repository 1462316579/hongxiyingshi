import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/mobile_api.dart';
import '../models/ads_model.dart';

/// 后台“自定义广告”展示（/v1/advert/config -> adverts）。
class CustomAdWidget extends StatelessWidget {
  final int position;
  final double height;
  final EdgeInsetsGeometry margin;
  final BorderRadius borderRadius;
  const CustomAdWidget({
    super.key,
    required this.position,
    this.height = 90,
    this.margin = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    this.borderRadius = const BorderRadius.all(Radius.circular(10)),
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AdsManager.instance.revision,
      builder: (context, _, __) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        final ads = AdsManager.instance.customAdvertsForPosition(
          position,
          dark: dark,
        );
        if (ads.isEmpty) return const SizedBox.shrink();
        if (ads.length == 1) return _item(context, ads.first);
        return Padding(
          padding: margin,
          child: SizedBox(
            height: height,
            child: PageView.builder(
              itemCount: ads.length,
              itemBuilder: (context, i) =>
                  _item(context, ads[i], pad: EdgeInsets.zero),
            ),
          ),
        );
      },
    );
  }

  Widget _item(
    BuildContext context,
    CustomAdvert ad, {
    EdgeInsetsGeometry? pad,
  }) {
    return Padding(
      padding: pad ?? margin,
      child: GestureDetector(
        onTap: () => _onTap(context, ad),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: CachedNetworkImage(
            imageUrl: MobileApi.instance.imageUrl(ad.content),
            height: height,
            width: double.infinity,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => const SizedBox.shrink(),
            placeholder: (_, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }

  Future<void> _onTap(BuildContext context, CustomAdvert ad) async {
    final link = ad.reqContent.trim();
    if (link.isEmpty) return;
    final uri = Uri.tryParse(link);
    if (uri == null) return;
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    // 非 http 链接也尝试打开（兼容自定义 scheme）
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// 图标型自定义广告（position=1）。
class CustomAdIconRow extends StatelessWidget {
  final int position;
  const CustomAdIconRow({super.key, this.position = 1});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AdsManager.instance.revision,
      builder: (context, _, __) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        final ads = AdsManager.instance.customAdvertsForPosition(
          position,
          dark: dark,
        );
        if (ads.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Wrap(
            spacing: 16,
            runSpacing: 10,
            children: ads
                .map(
                  (ad) => GestureDetector(
                    onTap: () async {
                      final link = ad.reqContent.trim();
                      if (link.isEmpty) return;
                      final uri = Uri.tryParse(link);
                      if (uri != null)
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                    },
                    child: SizedBox(
                      width: 56,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: CachedNetworkImage(
                              imageUrl: MobileApi.instance.imageUrl(ad.content),
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => Container(
                                width: 44,
                                height: 44,
                                color: Colors.black12,
                                child: const Icon(Icons.image, size: 20),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            ad.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        );
      },
    );
  }
}

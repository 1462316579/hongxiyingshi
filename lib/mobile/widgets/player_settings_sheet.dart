import 'package:flutter/material.dart';

import '../theme/glass_theme.dart';
import 'liquid_glass.dart';

/// 播放器画面比例。
enum PlayerAspectMode {
  auto('自适应', Icons.fit_screen_rounded),
  fill('拉伸铺满', Icons.aspect_ratio_rounded),
  cover('裁剪铺满', Icons.crop_rounded),
  ratio169('16:9', Icons.crop_16_9_rounded),
  ratio43('4:3', Icons.crop_7_5_rounded);

  const PlayerAspectMode(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// 片头片尾跳过配置(秒,0 表示不跳过)。
class SkipRange {
  const SkipRange({this.intro = 0, this.outro = 0});

  final int intro;
  final int outro;

  SkipRange copyWith({int? intro, int? outro}) =>
      SkipRange(intro: intro ?? this.intro, outro: outro ?? this.outro);
}

/// 画面比例选择弹层。
Future<PlayerAspectMode?> showAspectModeSheet(
  BuildContext context, {
  required PlayerAspectMode current,
}) async {
  return showGlassSheet<PlayerAspectMode>(
    context,
    builder: (sheetContext) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '画面比例',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: GlassPalette.ink,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final mode in PlayerAspectMode.values)
                GestureDetector(
                  onTap: () => Navigator.of(sheetContext).pop(mode),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: mode == current
                            ? GlassPalette.accent
                            : Colors.white.withValues(alpha: 0.16),
                        width: 1.2,
                      ),
                      color: mode == current
                          ? GlassPalette.accent.withValues(alpha: 0.18)
                          : Colors.white.withValues(alpha: 0.05),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          mode.icon,
                          size: 16,
                          color: mode == current
                              ? GlassPalette.accent
                              : GlassPalette.inkSoft,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          mode.label,
                          style: TextStyle(
                            fontSize: 13,
                            color: mode == current
                                ? GlassPalette.accent
                                : GlassPalette.ink,
                            fontWeight: mode == current
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}

/// 片头片尾跳过设置弹层。
Future<SkipRange?> showSkipRangeSheet(
  BuildContext context, {
  required SkipRange current,
}) async {
  return showGlassSheet<SkipRange>(
    context,
    builder: (sheetContext) {
      var intro = current.intro;
      var outro = current.outro;
      return StatefulBuilder(
        builder: (context, setState) {
          Widget buildStepper({
            required String label,
            required int value,
            required ValueChanged<int> onChanged,
          }) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    color: GlassPalette.inkSoft,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    GlassIconButton(
                      icon: Icons.remove_rounded,
                      size: 36,
                      iconSize: 18,
                      onTap: () =>
                          onChanged((value - 5).clamp(0, 600)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: Colors.white.withValues(alpha: 0.06),
                        ),
                        child: Center(
                          child: Text(
                            value == 0 ? '不跳过' : '$value 秒',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: GlassPalette.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    GlassIconButton(
                      icon: Icons.add_rounded,
                      size: 36,
                      iconSize: 18,
                      onTap: () =>
                          onChanged((value + 5).clamp(0, 600)),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => onChanged(0),
                      child: const Text(
                        '清零',
                        style: TextStyle(
                          fontSize: 12,
                          color: GlassPalette.inkFaint,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '片头片尾跳过',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: GlassPalette.ink,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '0 表示不跳过。播放时自动跳过片头,片尾触发自动下一集。',
                style: TextStyle(
                  fontSize: 11,
                  color: GlassPalette.inkFaint,
                ),
              ),
              const SizedBox(height: 18),
              buildStepper(
                label: '片头',
                value: intro,
                onChanged: (v) => setState(() => intro = v),
              ),
              const SizedBox(height: 16),
              buildStepper(
                label: '片尾',
                value: outro,
                onChanged: (v) => setState(() => outro = v),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: GlassPill(
                      label: '取消',
                      onTap: () => Navigator.of(sheetContext).pop(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: GradientButton(
                      label: '保存',
                      icon: Icons.check_rounded,
                      onTap: () => Navigator.of(sheetContext)
                          .pop(SkipRange(intro: intro, outro: outro)),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );
    },
  );
}

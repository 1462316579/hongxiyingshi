import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

/// 主题与偏好设置:强调色、弹幕默认、默认倍速、片头片尾默认、字号。
class ThemeSettingsPage extends StatefulWidget {
  const ThemeSettingsPage({super.key});

  @override
  State<ThemeSettingsPage> createState() => _ThemeSettingsPageState();
}

class _ThemeSettingsPageState extends State<ThemeSettingsPage> {
  // Keys 与 player_page / main.dart 保持一致
  static const _kAccent = 'theme_accent_color';
  static const _kBlur = 'theme_blur_strength';
  static const _kDanmakuEnabled = 'player_danmaku_enabled';
  static const _kDanmakuFont = 'player_danmaku_font';
  static const _kDefaultRate = 'player_default_rate';
  static const _kSkipIntro = 'player_skip_intro';
  static const _kSkipOutro = 'player_skip_outro';
  static const _kTextScale = 'theme_text_scale';

  static const _presets = <(String, Color)>[
    ('极光青', GlassPalette.accent),
    ('流光紫', GlassPalette.violet),
    ('樱花粉', GlassPalette.pink),
    ('薄荷绿', GlassPalette.mint),
    ('琥珀金', GlassPalette.amber),
    ('深空蓝', Color(0xFF2BB8FF)),
  ];

  int _accent = GlassPalette.accent.toARGB32();
  double _blur = 22;
  bool _danmakuEnabled = true;
  double _danmakuFont = 16;
  double _defaultRate = 1.0;
  int _skipIntro = 0;
  int _skipOutro = 0;
  double _textScale = 1.0;

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _accent = prefs.getInt(_kAccent) ?? GlassPalette.accent.toARGB32();
      _blur = prefs.getDouble(_kBlur) ?? 22;
      _danmakuEnabled = prefs.getBool(_kDanmakuEnabled) ?? true;
      _danmakuFont = prefs.getDouble(_kDanmakuFont) ?? 16;
      _defaultRate = prefs.getDouble(_kDefaultRate) ?? 1.0;
      _skipIntro = prefs.getInt(_kSkipIntro) ?? 0;
      _skipOutro = prefs.getInt(_kSkipOutro) ?? 0;
      _textScale = prefs.getDouble(_kTextScale) ?? 1.0;
      _loading = false;
    });
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kAccent, _accent);
    await prefs.setDouble(_kBlur, _blur);
    await prefs.setBool(_kDanmakuEnabled, _danmakuEnabled);
    await prefs.setDouble(_kDanmakuFont, _danmakuFont);
    await prefs.setDouble(_kDefaultRate, _defaultRate);
    await prefs.setInt(_kSkipIntro, _skipIntro);
    await prefs.setInt(_kSkipOutro, _skipOutro);
    await prefs.setDouble(_kTextScale, _textScale);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const GlassScaffold(child: GlassLoading());
    }
    return GlassScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  size: 40,
                  iconSize: 18,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 12),
                const Text(
                  '主题设置',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: GlassPalette.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const SectionHeader(title: '强调色', subtitle: '重启后生效'),
            _buildAccentPicker(),
            const SizedBox(height: 24),
            const SectionHeader(title: '字号'),
            _buildTextScaleSlider(),
            const SizedBox(height: 24),
            const SectionHeader(title: '背景模糊强度'),
            _buildBlurSlider(),
            const SizedBox(height: 24),
            const SectionHeader(title: '播放器默认'),
            _buildPlayerDefaults(),
            const SizedBox(height: 24),
            const SectionHeader(title: '片头片尾默认(秒)'),
            _buildSkipDefaults(),
            const SizedBox(height: 32),
            GradientButton(
              label: '保存',
              icon: Icons.check_rounded,
              onTap: () async {
                await _save();
                if (!context.mounted) return;
                showGlassMessage(context, '已保存,部分项重启后生效');
                Navigator.of(context).maybePop();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccentPicker() {
    return LiquidGlass(
      radius: GlassPalette.radiusLg,
      blur: 18,
      padding: const EdgeInsets.all(16),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (label, color) in _presets)
            GestureDetector(
              onTap: () => setState(() => _accent = color.toARGB32()),
              child: Container(
                width: 88,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _accent == color.toARGB32()
                        ? color
                        : Colors.white.withValues(alpha: 0.12),
                    width: _accent == color.toARGB32() ? 1.6 : 1,
                  ),
                  color: _accent == color.toARGB32()
                      ? color.withValues(alpha: 0.18)
                      : Colors.white.withValues(alpha: 0.04),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11,
                        color: _accent == color.toARGB32()
                            ? color
                            : GlassPalette.inkSoft,
                        fontWeight: _accent == color.toARGB32()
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
    );
  }

  Widget _buildTextScaleSlider() {
    return LiquidGlass(
      radius: GlassPalette.radiusLg,
      blur: 18,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        children: [
          Slider(
            value: _textScale,
            min: 0.85,
            max: 1.25,
            divisions: 8,
            label: '${(_textScale * 100).round()}%',
            onChanged: (v) => setState(() => _textScale = v),
          ),
          Text(
            '当前 ${(_textScale * 100).round()}%',
            style: const TextStyle(
              fontSize: 12,
              color: GlassPalette.inkSoft,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBlurSlider() {
    return LiquidGlass(
      radius: GlassPalette.radiusLg,
      blur: 18,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        children: [
          Slider(
            value: _blur,
            min: 0,
            max: 40,
            divisions: 20,
            label: _blur.round().toString(),
            onChanged: (v) => setState(() => _blur = v),
          ),
          Text(
            '模糊 ${_blur.round()}',
            style: const TextStyle(
              fontSize: 12,
              color: GlassPalette.inkSoft,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerDefaults() {
    return LiquidGlass(
      radius: GlassPalette.radiusLg,
      blur: 18,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '默认开启弹幕',
                  style: TextStyle(fontSize: 13, color: GlassPalette.ink),
                ),
              ),
              Switch(
                value: _danmakuEnabled,
                onChanged: (v) => setState(() => _danmakuEnabled = v),
              ),
            ],
          ),
          const Divider(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  '弹幕字号',
                  style: TextStyle(fontSize: 13, color: GlassPalette.ink),
                ),
              ),
              Text(
                '${_danmakuFont.round()}',
                style: const TextStyle(
                  fontSize: 13,
                  color: GlassPalette.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Slider(
            value: _danmakuFont,
            min: 12,
            max: 28,
            divisions: 16,
            onChanged: (v) => setState(() => _danmakuFont = v),
          ),
          const Divider(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  '默认倍速',
                  style: TextStyle(fontSize: 13, color: GlassPalette.ink),
                ),
              ),
              Text(
                '${_defaultRate}x',
                style: const TextStyle(
                  fontSize: 13,
                  color: GlassPalette.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Slider(
            value: _defaultRate,
            min: 0.5,
            max: 3.0,
            divisions: 10,
            onChanged: (v) => setState(() => _defaultRate = v),
          ),
        ],
      ),
    );
  }

  Widget _buildSkipDefaults() {
    return LiquidGlass(
      radius: GlassPalette.radiusLg,
      blur: 18,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _stepper(
            label: '片头',
            value: _skipIntro,
            onChanged: (v) => setState(() => _skipIntro = v),
          ),
          const SizedBox(height: 14),
          _stepper(
            label: '片尾',
            value: _skipOutro,
            onChanged: (v) => setState(() => _skipOutro = v),
          ),
        ],
      ),
    );
  }

  Widget _stepper({
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: GlassPalette.ink),
          ),
        ),
        GlassIconButton(
          icon: Icons.remove_rounded,
          size: 32,
          iconSize: 16,
          onTap: () => onChanged((value - 5).clamp(0, 600)),
        ),
        Expanded(
          child: Center(
            child: Text(
              value == 0 ? '不跳过' : '$value 秒',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: GlassPalette.accent,
              ),
            ),
          ),
        ),
        GlassIconButton(
          icon: Icons.add_rounded,
          size: 32,
          iconSize: 16,
          onTap: () => onChanged((value + 5).clamp(0, 600)),
        ),
      ],
    );
  }
}

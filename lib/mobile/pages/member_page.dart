import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/navigation.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';
import 'recharge_page.dart';

/// 会员状态与后台配置的会员商品。
class MemberPage extends StatefulWidget {
  const MemberPage({super.key});

  @override
  State<MemberPage> createState() => _MemberPageState();
}

class _MemberPageState extends State<MemberPage> {
  final MobileApi _api = MobileApi.instance;

  bool _loading = true;
  String? _error;
  Map<String, dynamic> _current = const {};
  List<Map<String, dynamic>> _levels = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.fetchMemberInfo();
      final levels = asList(data['levels'])
          .map(asMap)
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _current = asMap(data['current']);
        _levels = levels;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  String _expireText() {
    final timestamp = asInt(_current['end_time']);
    if (timestamp <= 0) return '尚未开通会员';
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '有效期至 ${date.year}-$month-$day';
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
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
                    '会员中心',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: GlassPalette.ink,
                    ),
                  ),
                ),
                GlassIconButton(
                  icon: Icons.refresh_rounded,
                  size: 40,
                  iconSize: 19,
                  onTap: _load,
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const GlassLoading(label: '正在加载会员信息')
                : _error != null
                    ? GlassErrorView(message: _error!, onRetry: _load)
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 80),
                          children: [
                            _buildCurrentCard(),
                            const SizedBox(height: 24),
                            const SectionHeader(
                              title: '会员套餐',
                              subtitle: '套餐与积分价格由站点后台配置',
                            ),
                            if (_levels.isEmpty)
                              const GlassEmpty(
                                message: '暂无会员套餐',
                                icon: Icons.workspace_premium_outlined,
                              )
                            else
                              ..._levels.map(_buildLevelCard),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentCard() {
    final isVip = asBool(_current['is_vip']);
    final groupName = asString(
      _current['group_name'],
      Session.instance.user?.groupLabel ?? '普通用户',
    );
    return LiquidGlass(
      radius: GlassPalette.radiusLg,
      blur: 22,
      padding: const EdgeInsets.all(20),
      borderColor: GlassPalette.amber.withValues(alpha: 0.28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: GlassPalette.warmGradient,
                  boxShadow: [
                    BoxShadow(
                      color: GlassPalette.amber.withValues(alpha: 0.2),
                      blurRadius: 20,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: Color(0xFF291706),
                  size: 27,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      groupName,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: GlassPalette.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isVip ? _expireText() : '当前未开通会员',
                      style: const TextStyle(
                        fontSize: 12,
                        color: GlassPalette.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              GlassPill(
                label: isVip ? '会员有效' : '普通用户',
                selected: isVip,
                selectedColor: GlassPalette.amber,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  '当前积分 ${Session.instance.user?.points ?? 0}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: GlassPalette.inkSoft,
                  ),
                ),
              ),
              GlassPill(
                label: '积分充值',
                icon: Icons.add_card_rounded,
                selected: true,
                selectedColor: GlassPalette.amber,
                compact: true,
                onTap: () async {
                  await openGlassPage(context, const RechargePage());
                  if (mounted) _load();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLevelCard(Map<String, dynamic> level) {
    final stock = asInt(level['stock']);
    final details = <String>[
      asString(level['group_name']),
      if (asInt(level['days']) > 0) '${asInt(level['days'])} 天',
      if (stock > 0) '库存 $stock',
    ].where((item) => item.isNotEmpty).join(' · ');
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 12,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const Icon(
            Icons.stars_rounded,
            color: GlassPalette.amber,
            size: 25,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  asString(level['name'], '会员套餐'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: GlassPalette.ink,
                  ),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    details,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: GlassPalette.inkFaint,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${asInt(level['points'])} 积分',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: GlassPalette.amber,
            ),
          ),
        ],
      ),
    );
  }
}

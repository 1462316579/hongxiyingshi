import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

/// 会员状态、会员套餐（积分商城VIP商品）与积分/金额商品。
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
  List<Map<String, dynamic>> _goods = const [];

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
      final goods = asList(data['goods'])
          .map(asMap)
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _current = asMap(data['current']);
        _levels = levels;
        _goods = goods;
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

  Future<void> _buyGoods(Map<String, dynamic> goods) async {
    final id = asInt(goods['goods_id'] ?? goods['id']);
    if (id <= 0) return;
    final points = asInt(goods['points']);
    final price = asString(goods['price']);
    final canPoints = points > 0;
    final canMoney = price.isNotEmpty && price != '0' && price != '0.0';
    final payType = canPoints ? 'points' : (canMoney ? 'money' : 'points');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(asString(goods['name'], '商品')),
        content: Text(
          canPoints
              ? '确认使用 $points 积分兑换？'
              : (canMoney ? '确认购买该商品（¥$price）？' : '确认购买该商品？'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('确认'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.buyMallGoods(goodsId: id, payType: payType);
      if (mounted) showGlassMessage(context, '购买成功');
      await Session.instance.refreshProfile();
      await _load();
    } catch (e) {
      if (mounted) showGlassMessage(context, '购买失败：$e');
    }
  }

  Future<void> _redeemCard() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('充值卡兑换'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(hintText: '请输入充值卡卡密'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('取消'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: Text('兑换'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (code == null || code.isEmpty) return;
    try {
      await _api.redeemCard(code);
      if (mounted) showGlassMessage(context, '兑换成功');
      await Session.instance.refreshProfile();
      await _load();
    } catch (e) {
      if (mounted) showGlassMessage(context, '兑换失败：$e');
    }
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
                      color: Theme.of(context).colorScheme.onSurface,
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
                          subtitle: '套餐由积分商城（VIP商品）配置',
                        ),
                        if (_levels.isEmpty)
                          const GlassEmpty(
                            message: '暂无会员套餐',
                            icon: Icons.workspace_premium_outlined,
                          )
                        else
                          ..._levels.map(_buildLevelCard),
                        const SizedBox(height: 20),
                        const SectionHeader(title: '积分商城', subtitle: '积分/金额商品'),
                        if (_goods.isEmpty)
                          const GlassEmpty(
                            message: '暂无商品',
                            icon: Icons.storefront_outlined,
                          )
                        else
                          ..._goods.map(_buildGoodsCard),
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
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isVip ? _expireText() : '当前未开通会员',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.82),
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
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.82),
                  ),
                ),
              ),
              GlassPill(
                label: '充值卡兑换',
                icon: Icons.confirmation_number_outlined,
                selected: true,
                selectedColor: GlassPalette.amber,
                compact: true,
                onTap: _redeemCard,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLevelCard(Map<String, dynamic> level) {
    return GestureDetector(
      onTap: () => _buyGoods(level),
      child: _buildLevelCardBody(level),
    );
  }

  Widget _buildLevelCardBody(Map<String, dynamic> level) {
    final details = <String>[
      asString(level['group_name']),
      if (asInt(level['days']) > 0) '${asInt(level['days'])} 天',
    ].where((item) => item.isNotEmpty).join(' · ');
    final price = asString(level['price']);
    final points = asInt(level['points']);
    final priceText = [
      if (points > 0) '$points 积分',
      if (price.isNotEmpty && price != '0' && price != '0.0') '¥$price',
    ].join(' / ');
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 12,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const Icon(Icons.stars_rounded, color: GlassPalette.amber, size: 25),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  asString(level['name'], '会员套餐'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    details,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.62),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            priceText.isEmpty ? '-' : priceText,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: GlassPalette.amber,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGoodsCard(Map<String, dynamic> goods) {
    return GestureDetector(
      onTap: () => _buyGoods(goods),
      child: _buildGoodsCardBody(goods),
    );
  }

  Widget _buildGoodsCardBody(Map<String, dynamic> goods) {
    final price = asString(goods['price']);
    final points = asInt(goods['points']);
    final priceText = [
      if (points > 0) '$points 积分',
      if (price.isNotEmpty && price != '0' && price != '0.0') '¥$price',
    ].join(' / ');
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 12,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const Icon(
            Icons.redeem_rounded,
            color: GlassPalette.accent,
            size: 24,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Text(
              asString(goods['name'], '商品'),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            priceText.isEmpty ? '-' : priceText,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: GlassPalette.accent,
            ),
          ),
        ],
      ),
    );
  }
}

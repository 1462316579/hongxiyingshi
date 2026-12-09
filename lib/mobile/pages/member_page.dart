import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

/// 会员状态与会员套餐（对接后台会员套餐/VIP商品）。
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

  Future<void> _buyGoods(Map<String, dynamic> goods) async {
    final id = asInt(goods['goods_id'] ?? goods['id']);
    if (id <= 0) return;
    final points = asInt(goods['points']);
    final price = asString(goods['price']);
    final canPoints = points > 0;
    final canMoney = price.isNotEmpty && price != '0' && price != '0.0';
    if (!canPoints && !canMoney) {
      showGlassMessage(context, '该套餐未配置价格');
      return;
    }

    String payType = canPoints ? 'points' : 'money';
    if (canPoints && canMoney) {
      final selected = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(asString(goods['name'], '会员套餐')),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'points'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('积分购买（$points 积分）'),
              ),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'money'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('金额购买（¥$price）'),
              ),
            ),
          ],
        ),
      );
      if (selected == null) return;
      payType = selected;
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(asString(goods['name'], '会员套餐')),
          content: Text(
            payType == 'points'
                ? '确认使用 $points 积分兑换该套餐？'
                : '确认使用金额购买该套餐（¥$price）？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    try {
      final res = await _api.buyMallGoods(goodsId: id, payType: payType);
      if (payType == 'money') {
        final orderCode = asString(res['order_code'] ?? res['order_id']);
        final amount =
            double.tryParse(asString(res['price'], price)) ??
            double.tryParse(price) ??
            0;
        if (orderCode.isEmpty) {
          throw Exception(asString(res['msg'], '订单创建失败'));
        }
        if (!mounted) return;
        await _payOrder(orderCode: orderCode, amount: amount);
        return;
      }
      final msg = asString(res['msg'], '购买成功');
      if (mounted) showGlassMessage(context, msg);
      await Session.instance.refreshProfile();
      await _load();
    } catch (e) {
      if (mounted) showGlassMessage(context, '购买失败：$e');
    }
  }

  Future<void> _payOrder({
    required String orderCode,
    required double amount,
  }) async {
    final config = await _api.fetchPaymentConfig();
    final methods = asList(config['methods'])
        .map(asMap)
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    if (methods.isEmpty) {
      throw Exception('后台未配置支付方式');
    }
    String selectedMethod = asString(methods.first['type']);
    final types = asList(methods.first['paytypes'])
        .map(asMap)
        .toList(growable: false);
    String selectedPayType = types.isEmpty ? '' : asString(types.first['type']);
    if (!mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) {
          final currentMethod = methods.firstWhere(
            (m) => asString(m['type']) == selectedMethod,
            orElse: () => methods.first,
          );
          final payTypes = asList(currentMethod['paytypes'])
              .map(asMap)
              .toList(growable: false);
          if (!payTypes.any((p) => asString(p['type']) == selectedPayType)) {
            selectedPayType = payTypes.isEmpty
                ? ''
                : asString(payTypes.first['type']);
          }
          return AlertDialog(
            title: const Text('选择支付方式'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('订单金额：¥${amount.toStringAsFixed(2)}'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in methods)
                      ChoiceChip(
                        label: Text(asString(m['name'], asString(m['type']))),
                        selected: selectedMethod == asString(m['type']),
                        onSelected: (_) => setLocal(() {
                          selectedMethod = asString(m['type']);
                          final pts = asList(m['paytypes'])
                              .map(asMap)
                              .toList(growable: false);
                          selectedPayType = pts.isEmpty
                              ? ''
                              : asString(pts.first['type']);
                        }),
                      ),
                  ],
                ),
                if (payTypes.length > 1) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in payTypes)
                        ChoiceChip(
                          label: Text(asString(p['name'], asString(p['type']))),
                          selected: selectedPayType == asString(p['type']),
                          onSelected: (_) => setLocal(
                            () => selectedPayType = asString(p['type']),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('去支付'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true) return;

    final payResult = await _api.goPay(
      orderCode: orderCode,
      payType: selectedMethod,
      payment: selectedPayType,
    );
    final payUrl = asString(payResult['pay_url']);
    final qrCode = asString(payResult['code_url'] ?? payResult['qr_code']);
    if (!mounted) return;
    if (payUrl.isEmpty && qrCode.isEmpty) {
      throw Exception('未获取到支付链接');
    }
    final launchTarget = payUrl.isNotEmpty ? payUrl : qrCode;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('完成支付'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('订单号：$orderCode'),
            const SizedBox(height: 8),
            if (qrCode.isNotEmpty)
              SelectableText(qrCode, style: const TextStyle(fontSize: 12)),
            if (payUrl.isNotEmpty) ...[
              const SizedBox(height: 8),
              SelectableText(payUrl, style: const TextStyle(fontSize: 12)),
            ],
            const SizedBox(height: 8),
            const Text('支付完成后点击“我已支付”刷新会员状态。'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
          if (launchTarget.isNotEmpty)
            TextButton(
              onPressed: () async {
                final uri = Uri.tryParse(launchTarget);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              child: const Text('打开支付'),
            ),
          TextButton(
            onPressed: () async {
              final status = await _api.queryPaymentOrder(orderCode);
              if (asInt(status['order_status']) == 1) {
                await Session.instance.refreshProfile();
                if (context.mounted) Navigator.pop(context);
                if (mounted) {
                  showGlassMessage(this.context, '支付成功');
                  _load();
                }
              } else {
                if (mounted) showGlassMessage(this.context, '尚未收到支付结果，请稍后再试');
              }
            },
            child: const Text('我已支付'),
          ),
        ],
      ),
    );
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
                Expanded(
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
                          subtitle: '选择适合你的会员套餐',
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
    final groupName = asString(level['group_name']);
    final days = asInt(level['days']);
    final details = <String>[
      if (groupName.isNotEmpty) 'VIP会员组：$groupName',
      if (days > 0) 'VIP天数：$days 天',
    ].where((item) => item.isNotEmpty).join(' · ');
    final price = asString(level['price']);
    final points = asInt(level['points']);
    final hasPrice = price.isNotEmpty && price != '0' && price != '0.0';
    final hasPoints = points > 0;
    final priceText = [
      if (hasPoints) '$points 积分',
      if (hasPrice) '¥$price',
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
}

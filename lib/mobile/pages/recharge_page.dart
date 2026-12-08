import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

/// 积分充值：后台支付渠道、下单、扫码/跳转支付与订单轮询。
class RechargePage extends StatefulWidget {
  const RechargePage({super.key});

  @override
  State<RechargePage> createState() => _RechargePageState();
}

class _RechargePageState extends State<RechargePage> {
  final MobileApi _api = MobileApi.instance;
  final TextEditingController _amountController = TextEditingController(
    text: '10',
  );

  Map<String, dynamic> _config = const {};
  List<Map<String, dynamic>> _methods = const [];
  String _selectedMethod = '';
  String _selectedPayType = '';
  String? _orderCode;
  String? _payUrl;
  String? _qrCode;
  String _message = '';
  bool _loading = true;
  bool _submitting = false;
  bool _paid = false;
  bool _polling = false;
  String? _error;
  Timer? _pollTimer;
  int _pollCount = 0;

  @override
  void initState() {
    super.initState();
    _amountController.addListener(_onAmountChanged);
    _loadConfig();
  }

  void _onAmountChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _amountController.dispose();
    super.dispose();
  }

  double get _minAmount {
    final value = asDouble(_config['min']);
    return value > 0 ? value : 1;
  }

  double get _scale {
    final value = asDouble(_config['scale'], 1);
    return value > 0 ? value : 1;
  }

  int get _estimatedPoints {
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    return (amount * _scale).round();
  }

  List<Map<String, dynamic>> get _payTypes {
    for (final method in _methods) {
      if (asString(method['type']) == _selectedMethod) {
        return asList(method['paytypes'])
            .map(asMap)
            .where((item) => item.isNotEmpty)
            .toList(growable: false);
      }
    }
    return const [];
  }

  Future<void> _loadConfig() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final config = await _api.fetchPaymentConfig();
      final methods = asList(config['methods'])
          .map(asMap)
          .where((item) => item.isNotEmpty)
          .toList(growable: false);
      var selected = _selectedMethod;
      if (!methods.any((item) => asString(item['type']) == selected)) {
        selected = methods.isEmpty ? '' : asString(methods.first['type']);
      }
      if (!mounted) return;
      setState(() {
        _config = config;
        _methods = methods;
        _selectedMethod = selected;
        _loading = false;
      });
      _selectDefaultPayType();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _selectDefaultPayType() {
    final types = _payTypes;
    if (!types.any((item) => asString(item['type']) == _selectedPayType)) {
      _selectedPayType = types.isEmpty ? '' : asString(types.first['type']);
    }
  }

  Future<void> _createOrder() async {
    if (_submitting) return;
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    if (amount < _minAmount) {
      _showMessage('最低充值金额为 ¥${_minAmount.toStringAsFixed(2)}');
      return;
    }
    if (_selectedMethod.isEmpty) {
      _showMessage('后台尚未配置可用的支付方式');
      return;
    }

    _pollTimer?.cancel();
    setState(() {
      _submitting = true;
      _paid = false;
      _message = '正在创建订单…';
      _orderCode = null;
      _payUrl = null;
      _qrCode = null;
    });
    try {
      final order = await _api.createPaymentOrder(
        price: amount,
        payType: _selectedMethod,
      );
      final code = asString(order['order_code'] ?? order['order_id']);
      if (code.isEmpty) throw Exception('服务端未返回订单号');
      final payResult = await _api.goPay(
        orderCode: code,
        payType: _selectedMethod,
        payment: _selectedPayType,
      );
      if (!mounted) return;
      setState(() {
        _orderCode = code;
        _payUrl = asString(payResult['pay_url']);
        _qrCode = asString(payResult['code_url'] ?? payResult['qr_code']);
        _message = '订单已创建，请完成支付';
      });
      _startPolling(code);
      final launchTarget = _payUrl?.isNotEmpty == true ? _payUrl : _qrCode;
      if (launchTarget != null && launchTarget.isNotEmpty) {
        await _launch(launchTarget, showErrors: false);
      }
    } catch (error) {
      _showMessage('下单失败：$error');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _launch(String url, {bool showErrors = true}) async {
    try {
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.hasScheme) throw Exception('支付地址无效');
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && showErrors) _showMessage('无法打开支付页面，请扫码支付');
    } catch (error) {
      if (showErrors) _showMessage('无法打开支付页面：$error');
    }
  }

  void _startPolling(String orderCode) {
    _pollCount = 0;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (_polling || _paid) return;
      _pollCount++;
      if (_pollCount > 60) {
        _pollTimer?.cancel();
        return;
      }
      await _checkOrder(orderCode, silent: true);
    });
  }

  Future<void> _checkOrder(String code, {bool silent = false}) async {
    if (_polling) return;
    _polling = true;
    try {
      final status = await _api.queryPaymentOrder(code);
      if (asInt(status['order_status']) == 1) {
        _pollTimer?.cancel();
        await Session.instance.refreshProfile();
        if (!mounted) return;
        setState(() {
          _paid = true;
          _message = '支付成功，${asInt(status['order_points'])} 积分已到账';
        });
        if (!silent) showGlassMessage(context, _message);
      } else if (!silent) {
        _showMessage('尚未收到支付结果，请稍后再试');
      }
    } catch (error) {
      if (!silent) _showMessage('查单失败：$error');
    } finally {
      _polling = false;
    }
  }

  Future<void> _openOrders() async {
    try {
      final orders = await _api.fetchPaymentOrders();
      if (!mounted) return;
      await showGlassSheet<void>(
        context,
        builder: (sheetContext) => SizedBox(
          height: 420,
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '充值订单',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: orders.isEmpty
                    ? const GlassEmpty(message: '暂无充值订单')
                    : ListView.separated(
                        itemCount: orders.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final item = orders[index];
                          final paid = asInt(item['order_status']) == 1;
                          final code = asString(item['order_code']);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              '¥${asDouble(item['order_price']).toStringAsFixed(2)} · ${asInt(item['order_points'])} 积分',
                              style: TextStyle(
                                fontSize: 13.5,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                            subtitle: Text(
                              code,
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context).colorScheme.onSurface
                                    .withValues(alpha: 0.62),
                              ),
                            ),
                            trailing: paid
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: GlassPalette.mint,
                                  )
                                : TextButton(
                                    onPressed: () {
                                      Navigator.of(sheetContext).pop();
                                      _checkOrder(code);
                                    },
                                    child: Text('查单'),
                                  ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    } catch (error) {
      _showMessage('订单加载失败：$error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    setState(() => _message = message);
    showGlassMessage(context, message);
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
                    '充值中心',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                GlassIconButton(
                  icon: Icons.receipt_long_rounded,
                  size: 40,
                  iconSize: 19,
                  onTap: _openOrders,
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const GlassLoading(label: '正在加载支付配置')
                : _error != null
                ? GlassErrorView(message: _error!, onRetry: _loadConfig)
                : ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 80),
                    children: [
                      _buildBalanceCard(),
                      const SizedBox(height: 14),
                      _buildAmountCard(),
                      const SizedBox(height: 14),
                      _buildMethodCard(),
                      const SizedBox(height: 18),
                      GradientButton(
                        label: _paid ? '支付已完成' : '立即充值',
                        icon: _paid
                            ? Icons.check_circle_rounded
                            : Icons.payment_rounded,
                        loading: _submitting,
                        onTap: _submitting || _paid ? null : _createOrder,
                      ),
                      if (_orderCode != null) ...[
                        const SizedBox(height: 16),
                        _buildOrderCard(),
                      ],
                      if (_message.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          _message,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: _paid
                                ? GlassPalette.mint
                                : Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.62),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildBalanceCard() {
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 14,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_rounded,
            color: GlassPalette.accent,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '当前积分 ${Session.instance.user?.points ?? asInt(_config['user_points'])}',
              style: TextStyle(
                fontSize: 15,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          Text(
            '1 元 ≈ ${_scale.toStringAsFixed(2)} 积分',
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.45),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAmountCard() {
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 14,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '充值金额',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          GlassTextField(
            controller: _amountController,
            hintText: '最低 ${_minAmount.toStringAsFixed(2)} 元',
            icon: Icons.payments_outlined,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['5', '10', '30', '50', '100', '200'].map((amount) {
              return GlassPill(
                label: '¥$amount',
                compact: true,
                selected: _amountController.text.trim() == amount,
                onTap: () => setState(() => _amountController.text = amount),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Text(
            '预计到账 $_estimatedPoints 积分',
            style: TextStyle(fontSize: 12, color: GlassPalette.mint),
          ),
        ],
      ),
    );
  }

  Widget _buildMethodCard() {
    final payTypes = _payTypes;
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 14,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '支付方式',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          if (_methods.isEmpty)
            Text(
              '后台未配置支付渠道，请联系管理员',
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.62),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _methods.map((method) {
                final type = asString(method['type']);
                return GlassPill(
                  label: asString(method['name'], type),
                  compact: true,
                  selected: type == _selectedMethod,
                  onTap: () => setState(() {
                    _selectedMethod = type;
                    _selectedPayType = '';
                    _selectDefaultPayType();
                  }),
                );
              }).toList(),
            ),
          if (payTypes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: payTypes.map((method) {
                final type = asString(method['type']);
                return GlassPill(
                  label: asString(method['name'], type),
                  compact: true,
                  selected: type == _selectedPayType,
                  selectedColor: GlassPalette.violet,
                  onTap: () => setState(() => _selectedPayType = type),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOrderCard() {
    final qrData = _qrCode?.isNotEmpty == true ? _qrCode! : (_payUrl ?? '');
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 16,
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          SelectableText(
            '订单号：$_orderCode',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.62),
            ),
          ),
          if (qrData.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(
                data: qrData,
                version: QrVersions.auto,
                size: 190,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '使用对应支付应用扫码完成支付',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.45),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              if (_payUrl?.isNotEmpty == true)
                GlassPill(
                  label: '打开支付页',
                  icon: Icons.open_in_new_rounded,
                  compact: true,
                  onTap: () => _launch(_payUrl!),
                ),
              if (qrData.isNotEmpty)
                GlassPill(
                  label: '复制链接',
                  icon: Icons.copy_rounded,
                  compact: true,
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: qrData));
                    if (mounted) showGlassMessage(context, '支付链接已复制');
                  },
                ),
              GlassPill(
                label: '我已支付',
                icon: Icons.refresh_rounded,
                compact: true,
                selected: true,
                onTap: () => _checkOrder(_orderCode!),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/api/mobile_api.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';

/// 找回/重置密码:邮箱/手机 + 验证码 + 新密码。
class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _target = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _obscure1 = true;
  bool _obscure2 = true;
  bool _submitting = false;
  String? _error;

  int _countdown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _target.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _countdown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_countdown <= 1) {
        t.cancel();
        setState(() => _countdown = 0);
      } else {
        setState(() => _countdown -= 1);
      }
    });
  }

  Future<void> _sendCode() async {
    final to = _target.text.trim();
    if (to.isEmpty) {
      setState(() => _error = '请输入邮箱或手机号');
      return;
    }
    try {
      await MobileApi.instance.sendVerifyCode(ac: 'reset', to: to);
      if (!mounted) return;
      showGlassMessage(context, '验证码已发送');
      _startCountdown();
    } catch (e) {
      setState(() => _error = e is ApiException ? e.message : '发送失败: $e');
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final to = _target.text.trim();
    final code = _code.text.trim();
    final password = _password.text;
    final confirm = _confirm.text;

    if (to.isEmpty || code.isEmpty) {
      setState(() => _error = '请填写邮箱/手机号和验证码');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = '新密码至少 6 位');
      return;
    }
    if (password != confirm) {
      setState(() => _error = '两次密码输入不一致');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await MobileApi.instance.resetPassword(
        to: to,
        code: code,
        newPassword: password,
      );
      if (!mounted) return;
      showGlassMessage(context, '密码已重置,请重新登录');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e is ApiException ? e.message : e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlassIconButton(
              icon: Icons.arrow_back_ios_new_rounded,
              size: 40,
              iconSize: 18,
              onTap: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(height: 32),
            Text(
              '找回密码',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '通过邮箱/手机验证码重置密码',
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(height: 28),
            LiquidGlass(
              radius: GlassPalette.radiusLg,
              blur: 22,
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GlassTextField(
                    controller: _target,
                    hintText: '邮箱或手机号',
                    icon: Icons.alternate_email_rounded,
                    textInputAction: TextInputAction.next,
                    autofocus: true,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: GlassTextField(
                          controller: _code,
                          hintText: '验证码',
                          icon: Icons.verified_outlined,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 110,
                        child: GradientButton(
                          label: _countdown > 0 ? '${_countdown}s' : '发送验证码',
                          height: 50,
                          expand: false,
                          onTap: _countdown > 0 ? null : _sendCode,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GlassTextField(
                    controller: _password,
                    hintText: '新密码(至少 6 位)',
                    icon: Icons.lock_outline_rounded,
                    obscureText: _obscure1,
                    textInputAction: TextInputAction.next,
                    suffix: IconButton(
                      onPressed: () => setState(() => _obscure1 = !_obscure1),
                      icon: Icon(
                        _obscure1
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 19,
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.62),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  GlassTextField(
                    controller: _confirm,
                    hintText: '确认新密码',
                    icon: Icons.lock_reset_rounded,
                    obscureText: _obscure2,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    suffix: IconButton(
                      onPressed: () => setState(() => _obscure2 = !_obscure2),
                      icon: Icon(
                        _obscure2
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 19,
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.62),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(fontSize: 12, color: GlassPalette.pink),
                    ),
                  ],
                  const SizedBox(height: 20),
                  GradientButton(
                    label: '重置密码',
                    icon: Icons.key_rounded,
                    loading: _submitting,
                    onTap: _submit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

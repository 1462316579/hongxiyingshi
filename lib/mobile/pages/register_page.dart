import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/api/mobile_api.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _username = TextEditingController();
  final _nickname = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _invite = TextEditingController();

  bool _obscure1 = true;
  bool _obscure2 = true;
  bool _submitting = false;
  String? _error;

  bool _loadingConfig = true;
  bool _needEmail = false;
  bool _needPhone = false;
  bool _needCode = false;
  bool _needInvite = false;

  int _codeCountdown = 0;
  Timer? _codeTimer;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _codeTimer?.cancel();
    _username.dispose();
    _nickname.dispose();
    _email.dispose();
    _phone.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    _invite.dispose();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    try {
      final cfg = await MobileApi.instance.fetchRegisterConfig();
      if (!mounted) return;
      setState(() {
        _needPhone = _asBool(cfg['phone'] ?? cfg['phone_register']);
        _needInvite = _asBool(
          cfg['invite_required'] ?? cfg['invite'] ?? cfg['user_invite'],
        );
        _needEmail =
            !_needPhone && _asBool(cfg['email'] ?? cfg['email_register']);
        _needCode = _needPhone || _needEmail;
      });
    } catch (_) {
      // 配置拉取失败不阻塞注册
    } finally {
      if (mounted) setState(() => _loadingConfig = false);
    }
  }

  bool _asBool(dynamic value) =>
      value == true ||
      value == 1 ||
      value?.toString() == '1' ||
      value?.toString().toLowerCase() == 'true';

  void _startCountdown() {
    _codeTimer?.cancel();
    setState(() => _codeCountdown = 60);
    _codeTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_codeCountdown <= 1) {
        t.cancel();
        setState(() => _codeCountdown = 0);
      } else {
        setState(() => _codeCountdown -= 1);
      }
    });
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    final phone = _phone.text.trim();
    final target = _needPhone ? phone : email;
    if (target.isEmpty ||
        (_needEmail && !email.contains('@')) ||
        (_needPhone && target.length < 6)) {
      setState(() => _error = _needPhone ? '请输入有效手机号' : '请输入有效邮箱');
      return;
    }
    setState(() => _submitting = true);
    try {
      await MobileApi.instance.sendVerifyCode(
        ac: _needPhone ? 'phone' : 'email',
        to: target,
      );
      if (!mounted) return;
      showGlassMessage(context, '验证码已发送');
      _startCountdown();
    } catch (e) {
      setState(() => _error = e is ApiException ? e.message : '验证码发送失败: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final username = _username.text.trim();
    final password = _password.text;
    final confirm = _confirm.text;
    final email = _email.text.trim();
    final phone = _phone.text.trim();
    final code = _code.text.trim();

    if (username.length < 3) {
      setState(() => _error = '用户名至少 3 个字符');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = '密码至少 6 位');
      return;
    }
    if (password != confirm) {
      setState(() => _error = '两次密码输入不一致');
      return;
    }
    if ((_needEmail && (email.isEmpty || !email.contains('@'))) ||
        (_needPhone && phone.length < 6)) {
      setState(() => _error = _needPhone ? '请填写有效手机号' : '请填写有效邮箱');
      return;
    }
    if (_needCode && code.isEmpty) {
      setState(() => _error = '请输入验证码');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await Session.instance.register(
        username: username,
        password: password,
        nickname: _nickname.text.trim().isEmpty ? null : _nickname.text.trim(),
        email: _needEmail ? email : null,
        phone: _needPhone ? phone : null,
        code: code.isEmpty ? null : code,
        inviteCode: _invite.text.trim().isEmpty ? null : _invite.text.trim(),
      );
      if (!mounted) return;
      showGlassMessage(context, '注册成功,已自动登录');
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
              '创建账号',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '注册即可同步收藏、历史、弹幕与影评',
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
              child: _loadingConfig
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GlassTextField(
                          controller: _username,
                          hintText: '用户名(至少 3 个字符)',
                          icon: Icons.person_outline_rounded,
                          textInputAction: TextInputAction.next,
                          autofocus: true,
                        ),
                        const SizedBox(height: 12),
                        GlassTextField(
                          controller: _nickname,
                          hintText: '昵称(可选)',
                          icon: Icons.badge_outlined,
                          textInputAction: TextInputAction.next,
                        ),
                        if (_needEmail) ...[
                          const SizedBox(height: 12),
                          GlassTextField(
                            controller: _email,
                            hintText: '邮箱',
                            icon: Icons.mail_outline_rounded,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                          ),
                        ],
                        if (_needPhone) ...[
                          const SizedBox(height: 12),
                          GlassTextField(
                            controller: _phone,
                            hintText: '手机号',
                            icon: Icons.phone_outlined,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                          ),
                        ],
                        if (_needCode) ...[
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
                                  label: _codeCountdown > 0
                                      ? '${_codeCountdown}s 后重发'
                                      : '获取验证码',
                                  height: 50,
                                  expand: false,
                                  onTap: _codeCountdown > 0 || _submitting
                                      ? null
                                      : _sendCode,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (_needInvite) ...[
                          const SizedBox(height: 12),
                          GlassTextField(
                            controller: _invite,
                            hintText: '邀请码',
                            icon: Icons.card_giftcard_rounded,
                            textInputAction: TextInputAction.next,
                          ),
                        ],
                        const SizedBox(height: 12),
                        GlassTextField(
                          controller: _password,
                          hintText: '密码(至少 6 位)',
                          icon: Icons.lock_outline_rounded,
                          obscureText: _obscure1,
                          textInputAction: TextInputAction.next,
                          suffix: IconButton(
                            onPressed: () =>
                                setState(() => _obscure1 = !_obscure1),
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
                          hintText: '确认密码',
                          icon: Icons.lock_reset_rounded,
                          obscureText: _obscure2,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          suffix: IconButton(
                            onPressed: () =>
                                setState(() => _obscure2 = !_obscure2),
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
                          Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 15,
                                color: GlassPalette.pink,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: GlassPalette.pink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 20),
                        GradientButton(
                          label: '注册并登录',
                          icon: Icons.person_add_alt_1_rounded,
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

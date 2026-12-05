import 'dart:async';

import 'package:flutter/material.dart';

import '../mobile/core/api/api_client.dart';
import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/session.dart';
import 'pc_theme.dart';

/// PC 账户弹窗：未登录显示登录/注册表单，已登录显示账户信息与退出。
class PcAccountDialog extends StatelessWidget {
  const PcAccountDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Session.instance,
      builder: (context, _) {
        final session = Session.instance;
        if (session.isLoggedIn) {
          return _LoggedInDialog(session: session);
        }
        return const _AuthDialog();
      },
    );
  }
}

class _AuthDialog extends StatefulWidget {
  const _AuthDialog();

  @override
  State<_AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<_AuthDialog> {
  final _username = TextEditingController();
  final _nickname = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _invite = TextEditingController();

  bool _isRegister = false;
  bool _loading = false;
  bool _loadingConfig = false;
  String? _error;

  bool _needEmail = false;
  bool _needPhone = false;
  bool _needCode = false;
  bool _needInvite = false;
  int _codeCountdown = 0;
  Timer? _codeTimer;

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

  bool _asBool(dynamic value) =>
      value == true ||
      value == 1 ||
      value?.toString() == '1' ||
      value?.toString().toLowerCase() == 'true';

  Future<void> _loadRegisterConfig() async {
    if (_loadingConfig) return;
    setState(() => _loadingConfig = true);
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
    final target = _needPhone ? _phone.text.trim() : _email.text.trim();
    if (target.isEmpty ||
        (_needEmail && !target.contains('@')) ||
        (_needPhone && target.length < 6)) {
      setState(() => _error = _needPhone ? '请输入有效手机号' : '请输入有效邮箱');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await MobileApi.instance.sendVerifyCode(
        ac: _needPhone ? 'phone' : 'email',
        to: target,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('验证码已发送')));
      _startCountdown();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is ApiException ? e.message : '验证码发送失败: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitLogin() async {
    final username = _username.text.trim();
    final password = _password.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入用户名和密码');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Session.instance.login(username, password);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitRegister() async {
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
      _loading = true;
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
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is ApiException ? e.message : e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggleMode() {
    setState(() {
      _isRegister = !_isRegister;
      _error = null;
    });
    if (_isRegister) _loadRegisterConfig();
  }

  @override
  Widget build(BuildContext context) {
    final title = _isRegister ? '注册账号' : '登录账户';
    return AlertDialog(
      backgroundColor: PcColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: PcColors.line),
      ),
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _username,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: '用户名',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              if (_isRegister) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _nickname,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '昵称（可选）',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                ),
                if (_needEmail) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: '邮箱',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                  ),
                ],
                if (_needPhone) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: '手机号',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                ],
                if (_needCode) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _code,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: '验证码',
                            prefixIcon: Icon(Icons.verified_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          onPressed: (_loading || _codeCountdown > 0)
                              ? null
                              : _sendCode,
                          child: Text(
                            _codeCountdown > 0 ? '${_codeCountdown}s' : '获取验证码',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (_needInvite) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _invite,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: '邀请码',
                      prefixIcon: Icon(Icons.card_giftcard_rounded),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                textInputAction: _isRegister
                    ? TextInputAction.next
                    : TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: '密码',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                ),
                onSubmitted: (_) => _isRegister ? null : _submitLogin(),
              ),
              if (_isRegister) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _confirm,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: '确认密码',
                    prefixIcon: Icon(Icons.lock_reset_rounded),
                  ),
                  onSubmitted: (_) => _submitRegister(),
                ),
              ],
              if (_loadingConfig && _isRegister) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(color: PcColors.danger, fontSize: 13),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _loading
                    ? null
                    : (_isRegister ? _submitRegister : _submitLogin),
                icon: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _isRegister
                            ? Icons.person_add_alt_1_rounded
                            : Icons.login_rounded,
                        size: 18,
                      ),
                label: Text(_isRegister ? '注册并登录' : '登录'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _loading ? null : _toggleMode,
                child: Text(_isRegister ? '已有账号？去登录' : '没有账号？去注册'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
    );
  }
}

class _LoggedInDialog extends StatelessWidget {
  const _LoggedInDialog({required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    final user = session.user;
    return AlertDialog(
      backgroundColor: PcColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: PcColors.line),
      ),
      title: const Text('我的账户'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: PcColors.accent.withValues(alpha: 0.18),
                  child: Text(
                    (user?.displayName.isNotEmpty ?? false)
                        ? user!.displayName.substring(0, 1)
                        : '我',
                    style: const TextStyle(
                      color: PcColors.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.displayName ?? '已登录',
                        style: const TextStyle(
                          color: PcColors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${user?.groupLabel ?? '普通用户'} · ${user?.points ?? 0} 积分',
                        style: const TextStyle(
                          color: PcColors.textFaint,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              '接口地址：${session.apiBase}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: PcColors.textFaint, fontSize: 12.5),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        FilledButton.tonal(
          style: FilledButton.styleFrom(
            backgroundColor: PcColors.danger.withValues(alpha: 0.16),
            foregroundColor: PcColors.danger,
          ),
          onPressed: () async {
            await Session.instance.logout();
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('退出登录'),
        ),
      ],
    );
  }
}

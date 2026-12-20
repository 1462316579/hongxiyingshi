import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/navigation.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import 'register_page.dart';
import 'reset_password_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  static bool _opening = false;

  static Future<T?> open<T>(BuildContext context) async {
    if (_opening) return null;
    final route = ModalRoute.of(context);
    if (route is PageRoute && route.settings.name == '/login') return null;
    _opening = true;
    try {
      return await Navigator.of(context).push<T>(
        MaterialPageRoute(
          settings: const RouteSettings(name: '/login'),
          builder: (_) => const LoginPage(),
        ),
      );
    } finally {
      _opening = false;
    }
  }

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final username = _username.text.trim();
    final password = _password.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入用户名和密码');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await Session.instance.login(username, password);
      if (!mounted) return;
      showGlassMessage(context, '登录成功');
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error is ApiException ? error.message : error.toString();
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
            Row(
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  size: 40,
                  iconSize: 18,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const Spacer(),
              ],
            ),
            const SizedBox(height: 42),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/image/app_icon.png',
                width: 64,
                height: 64,
                cacheWidth: 128,
                cacheHeight: 128,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              '欢迎回来',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '登录后可同步收藏、观看历史与影评',
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.62),
              ),
            ),
            const SizedBox(height: 30),
            LiquidGlass(
              radius: GlassPalette.radiusLg,
              blur: 10,
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '账号登录',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 16),
                  GlassTextField(
                    controller: _username,
                    hintText: '用户名',
                    icon: Icons.person_outline_rounded,
                    textInputAction: TextInputAction.next,
                    autofocus: true,
                  ),
                  const SizedBox(height: 12),
                  GlassTextField(
                    controller: _password,
                    hintText: '密码',
                    icon: Icons.lock_outline_rounded,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    suffix: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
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
                    label: '登录',
                    icon: Icons.login_rounded,
                    loading: _submitting,
                    onTap: _submit,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    final result = await openGlassPage<bool>(
                      context,
                      const RegisterPage(),
                    );
                    if (!context.mounted) return;
                    if (result == true) {
                      Navigator.of(context).pop(true);
                    }
                  },
                  icon: const Icon(
                    Icons.person_add_alt_1_rounded,
                    size: 16,
                    color: GlassPalette.accent,
                  ),
                  label: Text(
                    '注册新账号',
                    style: TextStyle(fontSize: 12, color: GlassPalette.accent),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      openGlassPage(context, const ResetPasswordPage()),
                  child: Text(
                    '忘记密码?',
                    style: TextStyle(
                      fontSize: 12,
                      color: GlassPalette.accentDeep,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

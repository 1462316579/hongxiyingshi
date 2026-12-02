import 'package:flutter/material.dart';

import '../core/session.dart';
import '../reference/models/user_model.dart';
import 'avatar_crop_page.dart';

class UserPage extends StatefulWidget {
  const UserPage({super.key});

  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> {
  Future<void> _edit(
    BuildContext context, {
    required bool nickname,
    required String value,
  }) async {
    final label = nickname ? '昵称' : 'QQ';
    final pattern = nickname
        ? RegExp(r'^[\u4e00-\u9fa5a-zA-Z0-9]{1,20}$')
        : RegExp(r'^[0-9]{5,15}$');
    var input = value;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('修改$label'),
          content: TextFormField(
            autofocus: true,
            initialValue: value,
            keyboardType: nickname ? TextInputType.text : TextInputType.number,
            onChanged: (text) => setState(() => input = text.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: pattern.hasMatch(input)
                  ? () => Navigator.pop(context, input)
                  : null,
              child: const Text('提交'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !context.mounted) return;
    try {
      await Session.instance.updateProfile(
        nickname: nickname ? result : null,
        qq: nickname ? null : result,
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('保存失败：$error')));
    }
  }

  @override
  void initState() {
    super.initState();
    Session.instance.addListener(_refresh);
  }

  @override
  void dispose() {
    Session.instance.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('信息'), centerTitle: true),
      body: ListenableBuilder(
        listenable: Session.instance,
        builder: (context, _) {
          final user = UserStore().user;
          if (user == null) return const Center(child: Text('请先登录'));
          final avatar = user.avatar ?? '';
          final qq = user.qq ?? '';
          final url = avatar.isNotEmpty
              ? avatar
              : (qq.isEmpty ? '' : 'https://q1.qlogo.cn/g?b=qq&nk=$qq&s=100');
          const fallback = AssetImage('assets/image/touxiang.jpg');
          return ListView(
            children: [
              const SizedBox(height: 18),
              Center(
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () async {
                    await Navigator.of(context).push<bool>(
                      MaterialPageRoute(builder: (_) => const AvatarCropPage()),
                    );
                    if (mounted) setState(() {});
                  },
                  child: CircleAvatar(
                    radius: 36,
                    backgroundImage: fallback,
                    foregroundImage: url.isEmpty ? null : NetworkImage(url),
                    onForegroundImageError: url.isEmpty ? null : (_, _) {},
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Divider(height: 1),
              ListTile(
                title: const Text('用户昵称'),
                trailing: Text(user.nickname),
                onTap: () =>
                    _edit(context, nickname: true, value: user.nickname),
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text('QQ'),
                trailing: Text(qq),
                onTap: () => _edit(context, nickname: false, value: qq),
              ),
              const Divider(height: 1),
              ListTile(title: const Text('用户ID'), trailing: Text(user.userId)),
              const Divider(height: 1),
            ],
          );
        },
      ),
    );
  }
}

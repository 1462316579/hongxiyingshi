import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api/mobile_api.dart';
import '../core/session.dart';
import '../reference/models/user_model.dart';
import '../widgets/default_avatar_image.dart';
import '../widgets/liquid_glass.dart';

class UserPage extends StatefulWidget {
  const UserPage({super.key});

  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> {
  final _api = MobileApi.instance;
  bool _loadingConfig = true;
  bool _phoneEnabled = false;
  bool _emailEnabled = false;
  bool _portraitEnabled = false;
  bool _avatarUploading = false;
  String _bgImage = '';

  @override
  void initState() {
    super.initState();
    Session.instance.addListener(_refresh);
    _loadConfig();
    _loadBgConfig();
  }

  @override
  void dispose() {
    Session.instance.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  bool _asBool(dynamic v) =>
      v == true ||
      v == 1 ||
      v?.toString() == '1' ||
      v?.toString().toLowerCase() == 'true';

  Future<void> _loadConfig() async {
    try {
      final reg = await _api.fetchRegisterConfig();
      bool phone = _asBool(reg['phone'] ?? reg['phone_register']);
      bool email = _asBool(reg['email'] ?? reg['email_register']);
      final portraitEnabled = reg['portrait_status']?.toString() == '1';
      AppDefaultAvatar.instance.setPath(reg['portrait']?.toString());
      if (!mounted) return;
      setState(() {
        _phoneEnabled = phone;
        _emailEnabled = email;
        _portraitEnabled = portraitEnabled;
        _loadingConfig = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingConfig = false);
    }
  }

  Future<void> _loadBgConfig() async {
    try {
      final data = await _api.fetchAdvertConfig(platform: 'mobile');
      final cfg = data['config'];
      final map = cfg is Map
          ? Map<String, dynamic>.from(cfg)
          : <String, dynamic>{};
      final bg = (map['bg_image'] ?? data['bg_image'] ?? '').toString().trim();
      if (!mounted) return;
      setState(() => _bgImage = bg);
    } catch (_) {}
  }

  Future<void> _bindField({
    required String title,
    required String field,
    required String current,
  }) async {
    var input = current;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(current.isEmpty ? '绑定$title' : '修改$title'),
          content: TextFormField(
            autofocus: true,
            initialValue: current,
            keyboardType: field == 'phone'
                ? TextInputType.phone
                : TextInputType.emailAddress,
            decoration: InputDecoration(hintText: '请输入$title'),
            onChanged: (text) => setState(() => input = text.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: input.isEmpty
                  ? null
                  : () => Navigator.pop(context, input),
              child: const Text('确认'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    try {
      if (field == 'phone') {
        await Session.instance.updateProfile(phone: result);
      } else if (field == 'email') {
        await Session.instance.updateProfile(email: result);
      }
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$title已保存')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('保存失败：$e')));
    }
  }

  Future<void> _pickAvatar() async {
    if (!_portraitEnabled || _avatarUploading) return;
    try {
      final picker = ImagePicker();
      final xfile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        imageQuality: 92,
      );
      if (xfile == null || !mounted) return;
      final bytes = await xfile.readAsBytes();
      if (!mounted) return;

      setState(() => _avatarUploading = true);
      await Session.instance.updateAvatar(
        bytes,
        xfile.name.isNotEmpty ? xfile.name : 'avatar.jpg',
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('头像上传成功')));
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('头像上传失败：$e')));
    } finally {
      if (mounted) setState(() => _avatarUploading = false);
    }
  }

  Future<void> _saveProfile({
    String? nickname,
    String? gender,
    String? birthday,
  }) async {
    try {
      await _api.updateProfile(
        nickname: nickname,
        gender: gender,
        birthday: birthday,
      );
      await Session.instance.refreshProfile();
      if (mounted) setState(() {});
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('保存成功')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('保存失败：$e')));
    }
  }

  Future<void> _editNickname(String current) async {
    final ctrl = TextEditingController(text: current);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('修改昵称'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: '请输入昵称'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result == null) return;
    await _saveProfile(nickname: result);
  }

  Future<void> _editGender(String current) async {
    final options = const ['男', '女', '保密'];
    final result = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF1E2238)
          : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '选择性别',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            for (final o in options)
              ListTile(
                title: Center(
                  child: Text(
                    o,
                    style: TextStyle(
                      color: o == current
                          ? Colors.blue
                          : Theme.of(context).colorScheme.onSurface,
                      fontWeight: o == current
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
                onTap: () => Navigator.pop(ctx, o),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (result == null) return;
    await _saveProfile(gender: result);
  }

  Future<void> _editBirthday(String current) async {
    final now = DateTime.now();
    int year = now.year - 20;
    int month = 1;
    int day = 1;
    final parts = current.split('-');
    if (parts.length == 3) {
      year = int.tryParse(parts[0]) ?? year;
      month = int.tryParse(parts[1]) ?? month;
      day = int.tryParse(parts[2]) ?? day;
    }
    year = year.clamp(1950, now.year);
    month = month.clamp(1, 12);
    day = day.clamp(1, 31);

    final years = [for (int y = 1950; y <= now.year; y++) y];
    final months = [for (int m = 1; m <= 12; m++) m];
    List<int> daysIn(int y, int m) => [
      for (int d = 1; d <= DateTime(y, m + 1, 0).day; d++) d,
    ];

    int yIdx = years.indexOf(year);
    if (yIdx < 0) yIdx = years.length - 1;
    int mIdx = month - 1;
    int dIdx = (day - 1).clamp(0, daysIn(year, month).length - 1);

    final yCtrl = FixedExtentScrollController(initialItem: yIdx);
    final mCtrl = FixedExtentScrollController(initialItem: mIdx);
    final dCtrl = FixedExtentScrollController(initialItem: dIdx);

    String? result;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF1E2238)
          : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            final days = daysIn(years[yIdx], months[mIdx]);
            if (dIdx >= days.length) dIdx = days.length - 1;
            Widget col(
              List<int> items,
              FixedExtentScrollController ctrl,
              int selected,
              String suffix,
              void Function(int) onChanged,
            ) {
              return Expanded(
                child: ListWheelScrollView.useDelegate(
                  controller: ctrl,
                  itemExtent: 40,
                  physics: const FixedExtentScrollPhysics(),
                  onSelectedItemChanged: onChanged,
                  childDelegate: ListWheelChildBuilderDelegate(
                    childCount: items.length,
                    builder: (_, i) {
                      final sel = i == selected;
                      return Center(
                        child: Text(
                          '${items[i].toString().padLeft(2, '0')}$suffix',
                          style: TextStyle(
                            fontSize: sel ? 18 : 15,
                            fontWeight: sel ? FontWeight.w600 : FontWeight.w400,
                            color: sel
                                ? Theme.of(context).colorScheme.onSurface
                                : Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.45),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            }

            return SafeArea(
              child: SizedBox(
                height: 320,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('取消'),
                          ),
                          Expanded(
                            child: Center(
                              child: Text(
                                '选择生日',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                ),
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              final d = daysIn(years[yIdx], months[mIdx]);
                              final dd = d[dIdx.clamp(0, d.length - 1)];
                              result =
                                  '${years[yIdx]}-${months[mIdx].toString().padLeft(2, '0')}-${dd.toString().padLeft(2, '0')}';
                              Navigator.pop(ctx);
                            },
                            child: const Text('确定'),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Row(
                          children: [
                            col(
                              years,
                              yCtrl,
                              yIdx,
                              '年',
                              (i) => setSheet(() {
                                yIdx = i;
                                final ds = daysIn(years[yIdx], months[mIdx]);
                                if (dIdx >= ds.length) {
                                  dIdx = ds.length - 1;
                                  dCtrl.jumpToItem(dIdx);
                                }
                              }),
                            ),
                            col(
                              months,
                              mCtrl,
                              mIdx,
                              '月',
                              (i) => setSheet(() {
                                mIdx = i;
                                final ds = daysIn(years[yIdx], months[mIdx]);
                                if (dIdx >= ds.length) {
                                  dIdx = ds.length - 1;
                                  dCtrl.jumpToItem(dIdx);
                                }
                              }),
                            ),
                            col(
                              days,
                              dCtrl,
                              dIdx,
                              '日',
                              (i) => setSheet(() => dIdx = i),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    yCtrl.dispose();
    mCtrl.dispose();
    dCtrl.dispose();
    if (result == null) return;
    await _saveProfile(birthday: result);
  }

  @override
  Widget build(BuildContext context) {
    final user = Session.instance.user;
    final legacy = UserStore().user;
    final avatar = user?.avatar ?? legacy?.avatar ?? '';
    final phone = user?.phone ?? '';
    final email = user?.email ?? '';
    final nickname = user?.nickname ?? legacy?.nickname ?? '';
    final gender = user?.gender ?? '';
    final birthday = user?.birthday ?? '';
    final bgUrl = _api.imageUrl(_bgImage);
    final hasBg = bgUrl.isNotEmpty;
    final topColor = hasBg
        ? Colors.white
        : Theme.of(context).colorScheme.onSurface;

    return GlassScaffold(
      child: Column(
        children: [
          SizedBox(
            height: 280,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasBg)
                  Image.network(
                    bgUrl,
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    errorBuilder: (context, error, stackTrace) => Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF2B3245), Color(0xFF4A556F)],
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Theme.of(context).colorScheme.primary
                              .withValues(alpha: 0.18),
                          Theme.of(context).colorScheme.surface,
                        ],
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: hasBg ? 0.28 : 0.0),
                        Colors.black.withValues(alpha: hasBg ? 0.10 : 0.0),
                        Colors.black.withValues(alpha: hasBg ? 0.45 : 0.05),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.arrow_back_ios,
                                color: topColor,
                                size: 22,
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            Expanded(
                              child: Center(
                                child: Text(
                                  '账户与安全',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: topColor,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 48),
                          ],
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: _portraitEnabled ? _pickAvatar : null,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 84,
                              height: 84,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: avatar.isEmpty
                                    ? const DefaultAvatarImage()
                                    : Image.network(
                                        _api.imageUrl(avatar),
                                        fit: BoxFit.cover,
                                        errorBuilder: (
                                          context,
                                          error,
                                          stackTrace,
                                        ) => const DefaultAvatarImage(),
                                      ),
                              ),
                            ),
                            if (_avatarUploading)
                              const SizedBox(
                                width: 84,
                                height: 84,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        nickname.isNotEmpty
                            ? nickname
                            : (user?.username ?? '未登录'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: hasBg
                              ? Colors.white
                              : Theme.of(context).colorScheme.onSurface,
                          shadows: hasBg
                              ? const [
                                  Shadow(color: Colors.black38, blurRadius: 6),
                                ]
                              : null,
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loadingConfig
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      _divider(),
                      _tile(
                        '昵称',
                        nickname.isEmpty ? '未设置' : nickname,
                        onTap: () => _editNickname(nickname),
                      ),
                      _divider(),
                      _tile(
                        '性别',
                        gender.isEmpty ? '保密' : gender,
                        onTap: () =>
                            _editGender(gender.isEmpty ? '保密' : gender),
                      ),
                      _divider(),
                      _tile(
                        '生日',
                        birthday.isEmpty ? '未设置' : birthday,
                        onTap: () => _editBirthday(birthday),
                      ),
                      if (_phoneEnabled) ...[
                        _divider(),
                        _tile(
                          '手机号',
                          phone.isEmpty ? '未绑定' : phone,
                          trailingText: phone.isEmpty ? '绑定' : '已绑定',
                          trailingColor: phone.isEmpty
                              ? Colors.blue
                              : Colors.grey,
                          onTap: () => _bindField(
                            title: '手机号',
                            field: 'phone',
                            current: phone,
                          ),
                        ),
                      ],
                      if (_emailEnabled) ...[
                        _divider(),
                        _tile(
                          '邮箱',
                          email.isEmpty ? '未绑定' : email,
                          trailingText: email.isEmpty ? '绑定' : '已绑定',
                          trailingColor: email.isEmpty
                              ? Colors.blue
                              : Colors.grey,
                          onTap: () => _bindField(
                            title: '邮箱',
                            field: 'email',
                            current: email,
                          ),
                        ),
                      ],
                      if (Session.instance.isLoggedIn) ...[
                        const SizedBox(height: 24),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.red,
                                side: const BorderSide(color: Colors.redAccent),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () async {
                                await Session.instance.logout();
                                if (!context.mounted) return;
                                Navigator.of(context)
                                    .popUntil((route) => route.isFirst);
                              },
                              child: const Text(
                                '退出登录',
                                style: TextStyle(fontSize: 16),
                              ),
                            ),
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

  Widget _divider() =>
      Divider(height: 1, indent: 16, color: Colors.grey.shade200);

  Widget _tile(
    String title,
    String value, {
    VoidCallback? onTap,
    String? trailingText,
    Color? trailingColor,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
            ),
            if (trailingText != null) ...[
              const SizedBox(width: 8),
              Text(
                trailingText,
                style: TextStyle(
                  fontSize: 14,
                  color: trailingColor ?? Colors.grey,
                ),
              ),
            ],
            if (onTap != null) ...[
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, color: Colors.grey, size: 20),
            ],
          ],
        ),
      ),
    );
  }
}

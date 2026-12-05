import 'package:flutter/material.dart';

import '../mobile/core/api/mobile_api.dart';
import '../mobile/core/models/json_utils.dart';
import '../mobile/core/session.dart';
import 'pc_detail_page.dart';
import 'pc_theme.dart';
import 'pc_watch_room_page.dart';
import 'pc_widgets.dart';

/// PC 一起看：对接 `/v1/watch/list` / `create` / `join` / `close`。
class PcWatchTogetherPage extends StatefulWidget {
  const PcWatchTogetherPage({super.key});

  @override
  State<PcWatchTogetherPage> createState() => _PcWatchTogetherPageState();
}

class _PcWatchTogetherPageState extends State<PcWatchTogetherPage> {
  final MobileApi _api = MobileApi.instance;
  final TextEditingController _keywordController = TextEditingController();

  bool _loading = true;
  bool _joining = false;
  String? _error;
  String _keyword = '';
  List<Map<String, dynamic>> _rooms = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rooms = await _api.fetchWatchRooms(
        keyword: _keyword.isEmpty ? null : _keyword,
      );
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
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

  void _applyKeyword() {
    setState(() => _keyword = _keywordController.text.trim());
    _load();
  }

  int _roomId(Map<String, dynamic> room) =>
      asInt(room['room_id'] ?? room['id']);

  int _roomVodId(Map<String, dynamic> room) => asInt(room['vod_id']);

  String _roomName(Map<String, dynamic> room) =>
      asString(room['room_name'] ?? room['name'], '一起看');

  String _roomVodName(Map<String, dynamic> room) =>
      asString(room['vod_name'], '未命名影片');

  String _roomUser(Map<String, dynamic> room) =>
      asString(room['user_name'] ?? room['nickname'], '匿名');

  int _roomUsers(Map<String, dynamic> room) =>
      asInt(room['user_count'] ?? room['users'] ?? room['current_users']);

  int _roomMax(Map<String, dynamic> room) => asInt(room['max_users'], 10);

  bool _roomLocked(Map<String, dynamic> room) =>
      asString(room['password']).isNotEmpty || asBool(room['has_password']);

  Future<void> _join(Map<String, dynamic> room) async {
    final roomId = _roomId(room);
    if (roomId <= 0 || _joining) return;
    String password = '';
    if (_roomLocked(room)) {
      final entered = await _askPassword();
      if (entered == null) return;
      password = entered;
    }
    setState(() => _joining = true);
    try {
      final joined = await _api.joinWatchRoom(
        roomId: roomId,
        password: password.isEmpty ? null : password,
      );
      if (!mounted) return;
      final wsUrl = asString(joined['ws_url'] ?? room['ws_url']);
      final vodId = asInt(joined['vod_id'] ?? room['vod_id']);
      final vodName = asString(joined['vod_name'] ?? room['vod_name']);
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => PcWatchRoomPage(
            roomId: roomId,
            roomName: _roomName(room),
            wsUrl: wsUrl.isEmpty ? null : wsUrl,
            password: password,
            vodId: vodId > 0 ? vodId : null,
            vodName: vodName,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('加入失败：$error')));
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<String?> _askPassword() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('房间密码'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          onSubmitted: (v) => Navigator.of(context).pop(v),
          decoration: const InputDecoration(hintText: '请输入密码'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('加入'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  Future<void> _createRoom() async {
    final result = await showDialog<PcWatchRoomCreateResult>(
      context: context,
      builder: (_) => const PcWatchRoomCreateDialog(),
    );
    if (result == null) return;
    try {
      final created = await _api.createWatchRoom(
        roomName: result.roomName,
        vodId: result.vodId,
        vodName: result.vodName,
        userName: result.userName,
        maxUsers: result.maxUsers,
        password: result.password.isEmpty ? null : result.password,
      );
      var roomId = asInt(created['room_id'] ?? created['id']);
      var wsUrl = asString(created['ws_url']);
      if (roomId > 0) {
        try {
          final joined = await _api.joinWatchRoom(
            roomId: roomId,
            password: result.password.isEmpty ? null : result.password,
          );
          wsUrl = asString(joined['ws_url']).isNotEmpty
              ? asString(joined['ws_url'])
              : wsUrl;
          roomId = asInt(joined['room_id'], roomId);
        } catch (_) {}
      }
      await _load();
      if (!mounted || roomId <= 0) return;
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => PcWatchRoomPage(
            roomId: roomId,
            roomName: result.roomName,
            wsUrl: wsUrl.isEmpty ? null : wsUrl,
            password: result.password,
            vodId: result.vodId > 0 ? result.vodId : null,
            vodName: result.vodName,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('创建失败：$error')));
    }
  }

  Future<void> _closeRoom(Map<String, dynamic> room) async {
    final roomId = _roomId(room);
    if (roomId <= 0) return;
    try {
      await _api.closeWatchRoom(roomId);
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('关闭失败：$error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PcColors.bg,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.groups_2_rounded,
                        color: PcColors.accent,
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        '一起看',
                        style: TextStyle(
                          color: PcColors.text,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${_rooms.length} 个房间',
                        style: const TextStyle(color: PcColors.textFaint),
                      ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: _createRoom,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('创建房间'),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: '刷新',
                        onPressed: _load,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      SizedBox(
                        width: 320,
                        child: TextField(
                          controller: _keywordController,
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: '搜索房间名或影片...',
                            isDense: true,
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 18,
                            ),
                            suffixIcon: AnimatedBuilder(
                              animation: _keywordController,
                              builder: (context, _) =>
                                  _keywordController.text.isEmpty
                                  ? const SizedBox.shrink()
                                  : IconButton(
                                      iconSize: 16,
                                      onPressed: () {
                                        _keywordController.clear();
                                        _keyword = '';
                                        _load();
                                      },
                                      icon: const Icon(Icons.close_rounded),
                                    ),
                            ),
                          ),
                          onSubmitted: (_) => _applyKeyword(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (_error != null)
            SliverToBoxAdapter(
              child: PcStatusView(
                message: _error!,
                icon: Icons.cloud_off_rounded,
                onRetry: _load,
              ),
            )
          else if (_rooms.isEmpty)
            const SliverToBoxAdapter(
              child: PcStatusView(
                message: '暂无一起看房间，创建一个吧',
                icon: Icons.groups_2_outlined,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 8, 32, 32),
              sliver: SliverList.separated(
                itemCount: _rooms.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final room = _rooms[index];
                  return _WatchRoomCard(
                    roomName: _roomName(room),
                    vodName: _roomVodName(room),
                    userName: _roomUser(room),
                    users: _roomUsers(room),
                    maxUsers: _roomMax(room),
                    locked: _roomLocked(room),
                    joining: _joining,
                    onJoin: () => _join(room),
                    onClose: () => _closeRoom(room),
                    onOpenVideo: () {
                      final vodId = _roomVodId(room);
                      if (vodId > 0) {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute(
                            builder: (_) => PcDetailPage(vodId: vodId),
                          ),
                        );
                      }
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _WatchRoomCard extends StatelessWidget {
  const _WatchRoomCard({
    required this.roomName,
    required this.vodName,
    required this.userName,
    required this.users,
    required this.maxUsers,
    required this.locked,
    required this.joining,
    required this.onJoin,
    required this.onClose,
    required this.onOpenVideo,
  });

  final String roomName;
  final String vodName;
  final String userName;
  final int users;
  final int maxUsers;
  final bool locked;
  final bool joining;
  final VoidCallback onJoin;
  final VoidCallback onClose;
  final VoidCallback onOpenVideo;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PcColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PcColors.line),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: PcColors.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.groups_2_rounded, color: PcColors.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        roomName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: PcColors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (locked)
                      const Icon(
                        Icons.lock_rounded,
                        size: 14,
                        color: PcColors.textFaint,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '影片：$vodName · 房主：$userName · $users/$maxUsers 人',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: PcColors.textFaint,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(onPressed: onOpenVideo, child: const Text('看影片')),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: joining ? null : onJoin,
            icon: const Icon(Icons.login_rounded, size: 16),
            label: const Text('加入'),
          ),
          IconButton(
            tooltip: '关闭房间',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, color: PcColors.textFaint),
          ),
        ],
      ),
    );
  }
}

class PcWatchRoomCreateResult {
  const PcWatchRoomCreateResult({
    required this.roomName,
    required this.vodId,
    required this.vodName,
    required this.userName,
    required this.maxUsers,
    required this.password,
  });

  final String roomName;
  final int vodId;
  final String vodName;
  final String userName;
  final int maxUsers;
  final String password;
}

class PcWatchRoomCreateDialog extends StatefulWidget {
  const PcWatchRoomCreateDialog({super.key});

  @override
  State<PcWatchRoomCreateDialog> createState() =>
      _PcWatchRoomCreateDialogState();
}

class _PcWatchRoomCreateDialogState extends State<PcWatchRoomCreateDialog> {
  final _roomName = TextEditingController(text: '一起看');
  final _vodId = TextEditingController();
  final _vodName = TextEditingController();
  final _password = TextEditingController();
  final _maxUsers = TextEditingController(text: '10');

  @override
  void dispose() {
    _roomName.dispose();
    _vodId.dispose();
    _vodName.dispose();
    _password.dispose();
    _maxUsers.dispose();
    super.dispose();
  }

  void _submit() {
    final vodId = int.tryParse(_vodId.text.trim()) ?? 0;
    if (vodId <= 0) return;
    Navigator.of(context).pop(
      PcWatchRoomCreateResult(
        roomName: _roomName.text.trim().isEmpty ? '一起看' : _roomName.text.trim(),
        vodId: vodId,
        vodName: _vodName.text.trim(),
        userName: Session.instance.user?.displayName ?? 'PC 用户',
        maxUsers: int.tryParse(_maxUsers.text.trim()) ?? 10,
        password: _password.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('创建一起看房间'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _roomName,
              decoration: const InputDecoration(labelText: '房间名'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _vodId,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '影片 vod_id'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _vodName,
              decoration: const InputDecoration(labelText: '影片名'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: '密码（可选）'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _maxUsers,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '人数上限'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('创建')),
      ],
    );
  }
}

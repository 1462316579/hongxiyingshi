import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/navigation.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';
import 'watch_room_page.dart';
import '../reference/utils/watch_room_events.dart';

/// 一起看房间大厅：浏览、搜索、创建和加入房间。
class WatchTogetherPage extends StatefulWidget {
  const WatchTogetherPage({
    super.key,
    this.vodId,
    this.vodName = '',
    this.initialSourceIndex = 0,
    this.initialEpisodeIndex = 0,
  });

  final int? vodId;
  final String vodName;
  final int initialSourceIndex;
  final int initialEpisodeIndex;

  @override
  State<WatchTogetherPage> createState() => _WatchTogetherPageState();
}

class _WatchTogetherPageState extends State<WatchTogetherPage> {
  final MobileApi _api = MobileApi.instance;
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _rooms = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    watchRoomRefresh.addListener(_onRefreshNotified);
    _loadRooms();
  }

  void _onRefreshNotified() {
    if (mounted) _loadRooms();
  }

  @override
  void dispose() {
    watchRoomRefresh.removeListener(_onRefreshNotified);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRooms() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rooms = await _api.fetchWatchRooms(
        vodId: widget.vodId,
        keyword: _searchController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _rooms = rooms
            .where(
              (room) =>
                  asInt(room['online_count'] ?? room['current_users']) > 0,
            )
            .toList(growable: false);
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

  Future<void> _showCreateSheet() async {
    final vodId = widget.vodId;
    if (vodId == null || vodId <= 0 || _busy) return;
    final user = Session.instance.user;
    if (user == null) {
      showGlassMessage(context, '请先登录');
      return;
    }
    final nameController = TextEditingController(
      text: '${user.displayName}的一起看',
    );
    final passwordController = TextEditingController();
    final result = await showGlassSheet<Map<String, String>>(
      context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '创建一起看房间',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: GlassPalette.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '正在观看：${widget.vodName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: GlassPalette.inkSoft),
          ),
          const SizedBox(height: 16),
          GlassTextField(
            controller: nameController,
            hintText: '房间名称',
            icon: Icons.meeting_room_outlined,
          ),
          const SizedBox(height: 12),
          GlassTextField(
            controller: passwordController,
            hintText: '房间密码（留空为公开房间）',
            icon: Icons.lock_outline_rounded,
            obscureText: true,
          ),
          const SizedBox(height: 18),
          GradientButton(
            label: '创建并进入',
            icon: Icons.groups_rounded,
            onTap: () {
              final name = nameController.text.trim();
              if (name.isEmpty) {
                showGlassMessage(sheetContext, '请输入房间名称');
                return;
              }
              Navigator.of(sheetContext)
                  .pop({'name': name, 'password': passwordController.text});
            },
          ),
        ],
      ),
    );
    if (result == null || !mounted) {
      nameController.dispose();
      passwordController.dispose();
      return;
    }
    setState(() => _busy = true);
    try {
      final created = await _api.createWatchRoom(
        roomName: result['name']!,
        vodId: vodId,
        vodName: widget.vodName,
        userName: user.displayName,
        password: result['password'] ?? '',
      );
      final roomId = asInt(created['room_id']);
      if (roomId <= 0) throw Exception(asString(created['msg'], '创建房间失败'));
      final info = await _api.joinWatchRoom(
        roomId: roomId,
        password: result['password'],
      );
      if (!mounted) return;
      await _openRoom(
        info,
        fallbackRoomName: result['name']!,
        password: result['password'] ?? '',
        useCurrentEpisode: true,
      );
    } catch (error) {
      if (mounted) showGlassMessage(context, '创建房间失败：$error');
    } finally {
      nameController.dispose();
      passwordController.dispose();
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) _loadRooms();
  }

  Future<void> _showRoomIdSheet() async {
    final idController = TextEditingController();
    final passwordController = TextEditingController();
    final result = await showGlassSheet<Map<String, String>>(
      context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '通过房间号加入',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: GlassPalette.ink,
            ),
          ),
          const SizedBox(height: 16),
          GlassTextField(
            controller: idController,
            hintText: '房间号',
            icon: Icons.tag_rounded,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          GlassTextField(
            controller: passwordController,
            hintText: '房间密码（如有）',
            icon: Icons.lock_outline_rounded,
            obscureText: true,
          ),
          const SizedBox(height: 18),
          GradientButton(
            label: '加入房间',
            icon: Icons.login_rounded,
            onTap: () => Navigator.of(sheetContext).pop({
              'id': idController.text.trim(),
              'password': passwordController.text,
            }),
          ),
        ],
      ),
    );
    final roomId = int.tryParse(result?['id'] ?? '') ?? 0;
    final password = result?['password'] ?? '';
    idController.dispose();
    passwordController.dispose();
    if (roomId <= 0 || !mounted) return;
    await _joinRoom(roomId, password: password);
  }

  Future<void> _showJoinSheet(Map<String, dynamic> room) async {
    final hasPassword = asBool(room['has_password']);
    final passwordController = TextEditingController();
    final confirmed = await showGlassSheet<bool>(
      context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            asString(room['room_name'], '一起看房间'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: GlassPalette.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '房间号 ${asInt(room['room_id'])} · ${asString(room['vod_name'])}',
            style: const TextStyle(fontSize: 12, color: GlassPalette.inkSoft),
          ),
          if (hasPassword) ...[
            const SizedBox(height: 16),
            GlassTextField(
              controller: passwordController,
              hintText: '请输入房间密码',
              icon: Icons.lock_outline_rounded,
              obscureText: true,
              autofocus: true,
            ),
          ],
          const SizedBox(height: 18),
          GradientButton(
            label: '加入房间',
            icon: Icons.play_arrow_rounded,
            onTap: () => Navigator.of(sheetContext).pop(true),
          ),
        ],
      ),
    );
    final password = passwordController.text;
    passwordController.dispose();
    if (confirmed != true || !mounted) return;
    await _joinRoom(
      asInt(room['room_id']),
      password: password,
      fallbackRoomName: asString(room['room_name']),
    );
  }

  Future<void> _joinRoom(
    int roomId, {
    String password = '',
    String fallbackRoomName = '',
  }) async {
    if (_busy || roomId <= 0) return;
    setState(() => _busy = true);
    try {
      final info = await _api.joinWatchRoom(roomId: roomId, password: password);
      if (!mounted) return;
      await _openRoom(
        info,
        fallbackRoomName: fallbackRoomName,
        password: password,
      );
    } catch (error) {
      if (mounted) showGlassMessage(context, '加入失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) _loadRooms();
  }

  Future<void> _openRoom(
    Map<String, dynamic> info, {
    required String fallbackRoomName,
    required String password,
    bool useCurrentEpisode = false,
  }) async {
    final roomId = asInt(info['room_id']);
    if (roomId <= 0) throw Exception('服务端未返回房间号');
    await openGlassPage(
      context,
      WatchRoomPage(
        roomId: roomId,
        roomName: asString(info['room_name'], fallbackRoomName),
        wsUrl: asString(info['ws_url']),
        password: password,
        vodId: asInt(info['vod_id'], widget.vodId ?? 0),
        vodName: asString(info['vod_name'], widget.vodName),
        initialSourceIndex: useCurrentEpisode ? widget.initialSourceIndex : 0,
        initialEpisodeIndex: useCurrentEpisode ? widget.initialEpisodeIndex : 0,
      ),
    );
    notifyWatchRoomChanged();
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
                    '一起看',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: GlassPalette.ink,
                    ),
                  ),
                ),
                GlassIconButton(
                  icon: Icons.tag_rounded,
                  size: 40,
                  iconSize: 19,
                  onTap: _busy ? null : _showRoomIdSheet,
                ),
                if (widget.vodId != null) ...[
                  const SizedBox(width: 8),
                  GlassIconButton(
                    icon: Icons.add_rounded,
                    size: 40,
                    iconSize: 21,
                    onTap: _busy ? null : _showCreateSheet,
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
            child: GlassTextField(
              controller: _searchController,
              hintText: '搜索房间、影片或房主',
              icon: Icons.search_rounded,
              onSubmitted: (_) => _loadRooms(),
              suffix: IconButton(
                icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                onPressed: _loadRooms,
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const GlassLoading(label: '正在加载房间')
                : _error != null
                ? GlassErrorView(message: _error!, onRetry: _loadRooms)
                : RefreshIndicator(
                    onRefresh: _loadRooms,
                    child: _rooms.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              GlassEmpty(
                                message: widget.vodId == null
                                    ? '暂无在线房间\n从影片详情页可以创建房间'
                                    : '当前影片暂无在线房间\n点击右上角 + 创建',
                                icon: Icons.groups_outlined,
                                actionLabel: widget.vodId == null
                                    ? null
                                    : '创建房间',
                                onAction: widget.vodId == null
                                    ? null
                                    : _showCreateSheet,
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            padding: const EdgeInsets.fromLTRB(18, 2, 18, 80),
                            itemCount: _rooms.length,
                            itemBuilder: (context, index) =>
                                _buildRoomCard(_rooms[index]),
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoomCard(Map<String, dynamic> room) {
    final online = asInt(room['online_count'] ?? room['current_users']);
    final maximum = asInt(room['max_users'], 10);
    final locked = asBool(room['has_password']);
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      blur: 10,
      onTap: _busy ? null : () => _showJoinSheet(room),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              color: GlassPalette.accent.withValues(alpha: 0.12),
            ),
            child: const Icon(Icons.movie_outlined, color: GlassPalette.accent),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        asString(room['room_name'], '一起看房间'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: GlassPalette.ink,
                        ),
                      ),
                    ),
                    if (locked)
                      const Icon(
                        Icons.lock_rounded,
                        size: 15,
                        color: GlassPalette.amber,
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '正在观看：${asString(room['vod_name'])}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: GlassPalette.inkSoft,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '房主 ${asString(room['creator_name'], '匿名')} · 房间号 ${asInt(room['room_id'])}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: GlassPalette.inkFaint,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            children: [
              const Icon(
                Icons.people_alt_rounded,
                size: 18,
                color: GlassPalette.mint,
              ),
              const SizedBox(height: 3),
              Text(
                '$online/$maximum',
                style: const TextStyle(
                  fontSize: 11,
                  color: GlassPalette.inkSoft,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

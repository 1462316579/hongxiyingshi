import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/session.dart';
import '../reference/utils/watch_room_events.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';
import 'watch_room_page.dart';
import 'watch_create_room_page.dart';

Map<String, String> _roomHeaderMap(dynamic value) {
  final result = <String, String>{};
  if (value is Map) {
    value.forEach((key, v) {
      final k = asString(key).trim();
      if (k.isNotEmpty) result[k] = asString(v).trim();
    });
    return result;
  }
  final text = asString(value).trim();
  if (text.isEmpty) return result;
  try {
    final decoded = jsonDecode(text);
    if (decoded is Map) {
      decoded.forEach((key, v) {
        final k = asString(key).trim();
        if (k.isNotEmpty) result[k] = asString(v).trim();
      });
    }
  } catch (_) {}
  return result;
}

class WatchTogetherPage extends StatefulWidget {
  const WatchTogetherPage({
    super.key,
    this.vodId,
    this.vodName = '',
    this.initialSourceIndex = 0,
    this.initialEpisodeIndex = 0,
    this.playUrl = '',
  });

  final int? vodId;
  final String vodName;
  final int initialSourceIndex;
  final int initialEpisodeIndex;
  final String playUrl;

  @override
  State<WatchTogetherPage> createState() => _WatchTogetherPageState();
}

class _WatchTogetherPageState extends State<WatchTogetherPage> {
  final MobileApi _api = MobileApi.instance;
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _rooms = const [];
  bool _loading = true;
  bool _busy = false;
  bool _showSearch = false;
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
              (r) =>
                  asInt(r['online_count']) > 0 ||
                  asString(r['status']) == 'active',
            )
            .toList(growable: false);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  // ignore: unused_element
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
          Text(
            '创建一起看房间',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '正在观看：${widget.vodName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: GlassPalette.inkSoft),
          ),
          const SizedBox(height: 16),
          GlassTextField(
            controller: nameController,
            hintText: '房间名称',
            icon: Icons.meeting_room_rounded,
          ),
          const SizedBox(height: 10),
          GlassTextField(
            controller: passwordController,
            hintText: '房间密码（可选）',
            icon: Icons.lock_outline_rounded,
            obscureText: true,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: Text('取消'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(sheetContext, {
                    'name': nameController.text.trim(),
                    'password': passwordController.text,
                  }),
                  child: Text('创建'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    nameController.dispose();
    passwordController.dispose();
    if (result == null) return;
    await _createRoom(result['name'] ?? '', result['password'] ?? '');
  }

  Future<void> _createRoom(String name, String password) async {
    setState(() => _busy = true);
    try {
      final res = await _api.createWatchRoom(
        roomName: name.isEmpty
            ? '${Session.instance.user?.displayName ?? '我'}的一起看'
            : name,
        vodId: widget.vodId!,
        vodName: widget.vodName,
        userName: Session.instance.user?.displayName ?? '我',
        password: password.isEmpty ? null : password,
        episodeIndex: widget.initialEpisodeIndex,
      );
      if (!mounted) return;
      final room = asMap(res['room']);
      final roomId = asInt(room['room_id'], asInt(res['room_id']));
      if (roomId <= 0) throw Exception('房间创建失败');
      await _openRoom(
        roomId: roomId,
        roomName: asString(room['room_name'], name),
        wsUrl: asString(res['ws_url']),
        tcpHost: asString(res['tcp_host']),
        tcpPort: asInt(res['tcp_port']),
        password: password,
        vodId: asInt(room['vod_id'], widget.vodId ?? 0),
        vodName: asString(room['vod_name'], widget.vodName),
        sourceIndex: widget.initialSourceIndex,
        episodeIndex: widget.initialEpisodeIndex,
      );
      _loadRooms();
    } catch (e) {
      if (mounted) showGlassMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinRoom(Map<String, dynamic> room) async {
    final roomId = asInt(room['room_id']);
    if (roomId <= 0 || _busy) return;
    final user = Session.instance.user;
    if (user == null) {
      showGlassMessage(context, '请先登录');
      return;
    }
    String password = '';
    if (room['has_password'] == true) {
      final ctrl = TextEditingController();
      final ok = await showGlassSheet<bool>(
        context,
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '输入房间密码',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            GlassTextField(
              controller: ctrl,
              hintText: '密码',
              icon: Icons.lock_outline_rounded,
              obscureText: true,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text('取消'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text('加入'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      password = ctrl.text;
      ctrl.dispose();
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      final res = await _api.joinWatchRoom(
        roomId: roomId,
        password: password.isEmpty ? null : password,
      );
      if (!mounted) return;
      final r = asMap(res['room']);
      await _openRoom(
        roomId: roomId,
        roomName: asString(r['room_name'], asString(room['room_name'])),
        wsUrl: asString(res['ws_url']),
        tcpHost: asString(res['tcp_host']),
        tcpPort: asInt(res['tcp_port']),
        password: password,
        vodId: asInt(r['vod_id'], asInt(room['vod_id'])),
        vodName: asString(r['vod_name'], asString(room['vod_name'])),
        sourceIndex: asInt(room['source_index']),
        episodeIndex: asInt(r['episode_index'], asInt(room['episode_index'])),
        // 复用房间记录里的已解析直链和请求头，进房不再重复解析
        playUrl: asString(res['play_url'], asString(room['play_url'])),
        playHeaders: _roomHeaderMap(res['play_headers']),
      );
      _loadRooms();
    } catch (e) {
      if (mounted) showGlassMessage(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRoom({
    required int roomId,
    required String roomName,
    required String wsUrl,
    required String tcpHost,
    required int tcpPort,
    required String password,
    required int vodId,
    required String vodName,
    required int sourceIndex,
    required int episodeIndex,
    String playUrl = '',
    Map<String, String>? playHeaders,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WatchRoomPage(
          roomId: roomId,
          roomName: roomName,
          wsUrl: wsUrl,
          tcpHost: tcpHost,
          tcpPort: tcpPort,
          password: password,
          vodId: vodId,
          vodName: vodName,
          playUrl: playUrl.isNotEmpty ? playUrl : null,
          playHeaders: playHeaders,
          initialSourceIndex: sourceIndex,
          initialEpisodeIndex: episodeIndex,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canCreate = (widget.vodId ?? 0) > 0;
    return GlassScaffold(
      child: Column(
        children: [
          _buildHeader(canCreate),
          _buildSearch(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildHeader(bool canCreate) {
    final iconColor = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Text(
              '一起看',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.search_rounded, color: iconColor),
            onPressed: () => setState(() => _showSearch = !_showSearch),
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: iconColor),
            onPressed: _loadRooms,
          ),
          IconButton(
            icon: Icon(Icons.add_rounded, color: iconColor),
            onPressed: _busy ? null : _openCreatePage,
          ),
        ],
      ),
    );
  }

  Widget _buildSearch() {
    if (!_showSearch) return const SizedBox(height: 8);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: GlassTextField(
        controller: _searchController,
        hintText: '搜索房间/影片名',
        icon: Icons.search_rounded,
        onSubmitted: (_) => _loadRooms(),
      ),
    );
  }

  Future<void> _openCreatePage() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WatchCreateRoomPage(
          initialVodId: widget.vodId,
          initialVodName: widget.vodName,
        ),
      ),
    );
    if (created == true) _loadRooms();
  }

  Widget _buildBody() {
    if (_loading)
      return const Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(GlassPalette.accent),
        ),
      );
    if (_error != null)
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: TextStyle(color: GlassPalette.inkSoft)),
            const SizedBox(height: 12),
            FilledButton(onPressed: _loadRooms, child: Text('重试')),
          ],
        ),
      );
    if (_rooms.isEmpty)
      return const GlassEmpty(
        message: '暂无房间，去视频详情页创建一个一起看房间吧',
        icon: Icons.live_tv_rounded,
      );
    return RefreshIndicator(
      color: GlassPalette.accent,
      onRefresh: _loadRooms,
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: 0.72,
        ),
        itemCount: _rooms.length,
        itemBuilder: (_, i) => _buildRoomCard(_rooms[i]),
      ),
    );
  }

  Widget _buildRoomCard(Map<String, dynamic> room) {
    final name = asString(room['room_name'], '一起看房间');
    final vodName = asString(room['vod_name']);
    final pic = asString(room['vod_pic']);
    final owner = asString(room['owner_name'], '房主');
    final ownerAvatar = asString(room['owner_avatar']);
    final online = asInt(room['online_count']);
    final maxUsers = asInt(room['max_users'], 10);
    final hasPassword = room['has_password'] == true;
    final episode = asString(room['episode_name']);
    final source = asString(room['source_name']);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: () => _joinRoom(room),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (pic.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: pic,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFEDEFF3),
                      ),
                    )
                  else
                    Container(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFFEDEFF3),
                      child: Icon(
                        Icons.movie_rounded,
                        color: isDark
                            ? Colors.white54
                            : const Color(0xFFB8C0CC),
                        size: 40,
                      ),
                    ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.15),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.35),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 40,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (hasPassword)
                    const Positioned(
                      top: 8,
                      right: 8,
                      child: Icon(
                        Icons.lock_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  Center(
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.28),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 8,
                    bottom: 8,
                    right: 8,
                    child: Text(
                      [source, episode].where((e) => e.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vodName.isNotEmpty ? vodName : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 10,
                        backgroundColor: isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : const Color(0xFFEDEFF3),
                        backgroundImage: ownerAvatar.isNotEmpty
                            ? CachedNetworkImageProvider(ownerAvatar)
                            : null,
                        child: ownerAvatar.isEmpty
                            ? Icon(
                                Icons.person,
                                size: 12,
                                color: isDark ? Colors.white70 : Colors.grey,
                              )
                            : null,
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF8A3D),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '房主',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          owner,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: 0.62),
                          ),
                        ),
                      ),
                      Text(
                        '$online/$maxUsers',
                        style: TextStyle(
                          fontSize: 10,
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.45),
                        ),
                      ),
                    ],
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

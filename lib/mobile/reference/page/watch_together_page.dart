import 'package:flutter/material.dart';
import 'package:idsfun/mobile/reference/utils/navigation_guard.dart';
import 'package:idsfun/mobile/reference/utils/watch_room_events.dart';
import 'package:idsfun/mobile/reference/services/api/ssl_management.dart';
import 'package:idsfun/mobile/reference/models/user_model.dart';
import 'package:idsfun/mobile/reference/page/watch_room_page.dart';
import 'package:idsfun/mobile/reference/widgets/glass_style.dart';

class WatchTogetherPage extends StatefulWidget {
  /// 从视频详情页进入时传入，创建房间会绑定该影片。
  final int? vodId;
  final String vodName;

  const WatchTogetherPage({super.key, this.vodId, this.vodName = ''});

  @override
  State<WatchTogetherPage> createState() => _WatchTogetherPageState();
}

class _WatchTogetherPageState extends State<WatchTogetherPage> {
  List<dynamic> _rooms = [];
  bool _isLoading = false;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    watchRoomRefresh.addListener(_onRefreshNotified);
    _loadRooms();
  }

  @override
  void dispose() {
    watchRoomRefresh.removeListener(_onRefreshNotified);
    _searchController.dispose();
    super.dispose();
  }

  void _onRefreshNotified() {
    if (mounted) _loadRooms();
  }

  Future<void> _loadRooms() async {
    setState(() => _isLoading = true);
    try {
      final api = OvoApiManager();
      final resp = await api.get(
        '/v1/watch/list',
        queryParameters: {
          'limit': 50,
          if (_searchQuery.isNotEmpty) 'keyword': _searchQuery,
          if (widget.vodId != null && widget.vodId! > 0) 'vod_id': widget.vodId,
        },
      );
      // Go 的 data 会被拆包，房间列表直接是 List。
      final rooms = resp is List
          ? resp
          : (resp is Map
                ? (resp['data'] ?? resp['list'] ?? <dynamic>[])
                : <dynamic>[]);
      if (!mounted) return;
      // 后端关闭空房间后仍可能有一帧残留；这里按实时在线数再过滤一次。
      final visibleRooms = (rooms is List ? rooms : <dynamic>[])
          .where((room) => room is Map && _roomOnlineCount(room) > 0)
          .toList();
      setState(() {
        _rooms = visibleRooms;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  void _onSearch() {
    setState(() => _searchQuery = _searchController.text.trim());
    _loadRooms();
  }

  void _showJoinDialog(Map room) {
    final hasPassword = room['has_password'] == true;
    final passwordController = TextEditingController();

    context
        .showSafeDialog(
          builder: (ctx) => AlertDialog(
            title: Text('加入房间'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  room['room_name'] ?? '',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                Text(
                  '房间号: ${room['room_id']}',
                  style: TextStyle(color: Colors.grey),
                ),
                Text(
                  '正在观看: ${room['vod_name'] ?? ''}',
                  style: TextStyle(color: Colors.grey),
                ),
                Text(
                  '在线人数: ${room['online_count'] ?? 0}/${room['max_users'] ?? 10}',
                  style: TextStyle(color: Colors.grey),
                ),
                if (hasPassword) ...[
                  SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    decoration: InputDecoration(
                      labelText: '请输入房间密码',
                      border: OutlineInputBorder(),
                    ),
                    obscureText: true,
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('取消'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _joinRoom(
                    room['room_id'],
                    password: passwordController.text,
                    roomName: room['room_name']?.toString() ?? '',
                  );
                },
                child: Text('加入'),
              ),
            ],
          ),
        )
        .whenComplete(passwordController.dispose);
  }

  Future<void> _joinRoom(
    int roomId, {
    String password = '',
    String roomName = '',
  }) async {
    final user = UserStore().user;
    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('请先登录')));
      return;
    }

    try {
      final api = OvoApiManager();
      final resp = await api.post(
        '/v1/watch/join',
        data: {'room_id': roomId, 'password': password},
      );

      // JoinRoom 成功后 Go 返回 room 信息 + ws_url，同时给 WS 握手授权。
      if (resp is Map) {
        if (!mounted) return;
        final info = resp['data'] is Map
            ? Map<String, dynamic>.from(resp['data'] as Map)
            : resp;
        await context.pushSafe(
          MaterialPageRoute(
            builder: (_) => WatchRoomPage(
              roomId: roomId,
              roomName: info['room_name']?.toString() ?? roomName,
              wsUrl: info['ws_url']?.toString(),
              password: password,
              vodId: int.tryParse(info['vod_id']?.toString() ?? ''),
              vodName: info['vod_name']?.toString() ?? '',
            ),
          ),
        );
        // 离开房间后刷新列表，同步在线人数/新房间。
        notifyWatchRoomChanged();
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('加入失败')));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('加入失败: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: glassInputDecoration(context, '搜索房间')
                          .copyWith(
                            prefixIcon: const Icon(Icons.search, size: 18),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                      _loadRooms();
                                    },
                                  )
                                : null,
                          ),
                      onSubmitted: (_) => _onSearch(),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _rooms.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.tv_off, size: 64, color: Colors.grey[400]),
                          const SizedBox(height: 16),
                          Text(
                            '暂无公开房间',
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '创建一个房间开始一起看吧',
                            style: TextStyle(color: Colors.grey[500]),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadRooms,
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _rooms.length,
                        itemBuilder: (context, index) {
                          final room = _rooms[index];
                          return _buildRoomCard(room);
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  int _roomOnlineCount(Map room) {
    final raw = room['online_count'] ?? room['current_users'] ?? 0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  Widget _buildRoomCard(Map room) {
    final onlineCount = _roomOnlineCount(room);
    final maxUsers = int.tryParse(room['max_users']?.toString() ?? '') ?? 10;
    final hasPassword = room['has_password'] == true;
    return Stack(
      children: [
        Card(
          margin: EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _showJoinDialog(room),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // 影视图标
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: Theme.of(context).primaryColor
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.movie_outlined,
                      color: Theme.of(context).primaryColor,
                    ),
                  ),
                  SizedBox(width: 12),
                  // 房间信息
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          room['room_name'] ?? '',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 4),
                        Text(
                          '正在观看: ${room['vod_name'] ?? ''}',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 13,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 4),
                        Text(
                          '创建者: ${room['creator_name'] ?? ''}',
                          style: TextStyle(
                            color: Colors.grey[500],
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8),
                  // 在线人数
                  Column(
                    children: [
                      Icon(Icons.person, size: 18, color: Colors.green),
                      Text(
                        '在线 $onlineCount/$maxUsers',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (hasPassword)
          Positioned(
            right: 12,
            top: 12,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock, size: 14, color: Colors.orange),
            ),
          ),
      ],
    );
  }
}

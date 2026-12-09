import 'package:flutter/material.dart';
import 'package:idsfun/mobile/core/api/api_client.dart';
import 'package:idsfun/mobile/reference/utils/navigation_guard.dart';
import 'package:idsfun/mobile/reference/utils/watch_room_events.dart';
import 'package:idsfun/mobile/reference/services/api/ssl_management.dart';
import 'package:idsfun/mobile/reference/page/watch_room_page.dart';
import 'package:idsfun/mobile/pages/watch_create_room_page.dart';
import 'package:idsfun/mobile/widgets/liquid_glass.dart';

class _RoomCacheEntry {
  const _RoomCacheEntry({required this.rooms, required this.loadedAt});

  final List<dynamic> rooms;
  final DateTime loadedAt;

  bool isFresh(Duration ttl, DateTime now) {
    final age = now.difference(loadedAt);
    return !age.isNegative && age < ttl;
  }
}

class WatchTogetherPage extends StatefulWidget {
  final int? vodId;
  final String vodName;
  const WatchTogetherPage({super.key, this.vodId, this.vodName = ''});

  @override
  State<WatchTogetherPage> createState() => _WatchTogetherPageState();
}

class _WatchTogetherPageState extends State<WatchTogetherPage> {
  List<dynamic> _rooms = [];
  bool _isLoading = false;
  bool _hasLoadedRooms = false;
  DateTime? _lastLoadedAt;
  String _lastQuery = '';
  int _loadGeneration = 0;
  final _searchController = TextEditingController();
  bool _showSearch = false;

  static const _roomCacheTtl = Duration(seconds: 30);
  static final Map<String, _RoomCacheEntry> _roomCache = {};

  String get _queryKey {
    final keyword = _searchController.text.trim();
    final vodId = widget.vodId != null && widget.vodId! > 0
        ? widget.vodId
        : null;
    final api = OvoApiManager();
    return [
      ApiClient.instance.baseUrl,
      api.getToken() ?? '',
      vodId ?? 0,
      keyword,
    ].join('\u0000');
  }

  Map<String, dynamic> get _queryParameters => {
    'limit': 50,
    if (_searchController.text.trim().isNotEmpty)
      'keyword': _searchController.text.trim(),
    if (widget.vodId != null && widget.vodId! > 0) 'vod_id': widget.vodId,
  };

  bool get _hasFreshRoomsCache {
    final loadedAt = _lastLoadedAt;
    if (!_hasLoadedRooms || loadedAt == null || _lastQuery != _queryKey) {
      return false;
    }
    final cached = _roomCache[_queryKey];
    return cached != null && cached.isFresh(_roomCacheTtl, DateTime.now());
  }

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
    if (mounted) _loadRooms(force: true);
  }

  Future<void> _loadRooms({bool force = false}) async {
    if (!mounted) return;

    final queryKey = _queryKey;
    final queryParameters = _queryParameters;
    final cached = _roomCache[queryKey];

    if (cached != null) {
      _rooms = List<dynamic>.from(cached.rooms);
      _hasLoadedRooms = true;
      _lastLoadedAt = cached.loadedAt;
      _lastQuery = queryKey;

      if (!force && _hasFreshRoomsCache) {
        _isLoading = false;
        if (mounted) setState(() {});
        return;
      }
    } else if (_hasLoadedRooms && _lastQuery != queryKey) {
      _rooms = [];
      _hasLoadedRooms = false;
      _lastLoadedAt = null;
      _lastQuery = '';
    }

    final requestId = ++_loadGeneration;
    setState(() => _isLoading = true);

    try {
      final api = OvoApiManager();
      final resp = await api.get(
        '/v1/watch/list',
        queryParameters: queryParameters,
      );
      final rooms = resp is List
          ? resp
          : (resp is Map
                ? (resp['data'] ?? resp['list'] ?? <dynamic>[])
                : <dynamic>[]);
      final visible = (rooms is List ? rooms : <dynamic>[])
          .where((r) => r is Map)
          .toList();

      if (!mounted || requestId != _loadGeneration) return;
      final loadedAt = DateTime.now();
      _roomCache[queryKey] = _RoomCacheEntry(
        rooms: List<dynamic>.from(visible),
        loadedAt: loadedAt,
      );
      setState(() {
        _rooms = visible;
        _isLoading = false;
        _hasLoadedRooms = true;
        _lastLoadedAt = loadedAt;
        _lastQuery = queryKey;
      });
    } catch (_) {
      if (!mounted || requestId != _loadGeneration) return;
      // Keep any cached rooms for this query visible when revalidation fails.
      setState(() => _isLoading = false);
    }
  }

  Future<void> _joinRoom(Map room) async {
    final hasPassword = room['has_password'] == true;
    final passwordController = TextEditingController();
    final password = await context.showSafeDialog<String>(
      builder: (ctx) => AlertDialog(
        title: const Text('加入房间'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              room['room_name']?.toString() ?? '',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              '正在观看: ${room['vod_name'] ?? ''}',
              style: const TextStyle(color: Colors.grey),
            ),
            Text(
              '在线人数: ${room['online_count'] ?? 0}',
              style: const TextStyle(color: Colors.grey),
            ),
            if (hasPassword) ...[
              const SizedBox(height: 12),
              TextField(
                controller: passwordController,
                decoration: const InputDecoration(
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
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, passwordController.text),
            child: const Text('加入'),
          ),
        ],
      ),
    );
    if (password == null) return;
    try {
      final api = OvoApiManager();
      final res = await api.post(
        '/v1/watch/join',
        data: {'room_id': room['room_id'], 'password': password},
      );
      final data = res is Map ? (res['data'] ?? res) : res;
      if (data is! Map) throw Exception('加入失败');
      if (!mounted) return;
      final r = data['room'] is Map ? data['room'] as Map : room;
      final joinedPlayUrl = (data['play_url'] ?? r['play_url'] ?? '')
          .toString()
          .trim();
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => WatchRoomPage(
            roomId: (room['room_id'] as num).toInt(),
            roomName: (r['room_name'] ?? room['room_name'] ?? '').toString(),
            wsUrl: (data['ws_url'] ?? '').toString(),
            tcpHost: (data['tcp_host'] ?? '').toString(),
            tcpPort: data['tcp_port'] is num
                ? (data['tcp_port'] as num).toInt()
                : 0,
            password: password,
            vodId: r['vod_id'] is num ? (r['vod_id'] as num).toInt() : null,
            vodName: (r['vod_name'] ?? '').toString(),
            // 复用房间记录里的已解析直链，进房不再重复解析
            playUrl: joinedPlayUrl.isEmpty ? null : joinedPlayUrl,
            initialSourceIndex: r['source_index'] is num
                ? (r['source_index'] as num).toInt()
                : 0,
            initialEpisodeIndex: r['episode_index'] is num
                ? (r['episode_index'] as num).toInt()
                : 0,
          ),
        ),
      );
      if (mounted) _loadRooms(force: true);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('加入失败: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    return GlassScaffold(
      bottomNav: null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '一起看',
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () => setState(() => _showSearch = !_showSearch),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: () => _loadRooms(force: true),
                ),
                IconButton(
                  icon: const Icon(Icons.add_rounded),
                  onPressed: () {
                    Navigator.of(context)
                        .push(
                          MaterialPageRoute(
                            builder: (_) => WatchCreateRoomPage(
                              initialVodId: widget.vodId,
                              initialVodName: widget.vodName,
                            ),
                          ),
                        )
                        .then((_) => _loadRooms(force: true));
                  },
                ),
              ],
            ),
          ),
          if (_showSearch)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: '搜索房间/影片名',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFF5F6FA),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (_) => _loadRooms(),
              ),
            ),
          Expanded(
            child: _isLoading && _rooms.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _rooms.isEmpty
                ? const Center(
                    child: Text('暂无房间', style: TextStyle(color: Colors.grey)),
                  )
                : RefreshIndicator(
                    onRefresh: () => _loadRooms(force: true),
                    child: GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 14,
                            childAspectRatio: 0.72,
                          ),
                      itemCount: _rooms.length,
                      itemBuilder: (_, i) {
                        final room = _rooms[i] as Map;
                        return _RoomCard(
                          room: room,
                          onTap: () => _joinRoom(room),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _RoomCard extends StatelessWidget {
  final Map room;
  final VoidCallback onTap;
  const _RoomCard({required this.room, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = (room['room_name'] ?? '一起看房间').toString();
    final vodName = (room['vod_name'] ?? '').toString();
    final pic = (room['vod_pic'] ?? '').toString();
    final owner = (room['owner_name'] ?? '房主').toString();
    final ownerAvatar = (room['owner_avatar'] ?? '').toString();
    final online = room['online_count'] ?? 0;
    final maxUsers = room['max_users'] ?? 10;
    final hasPassword = room['has_password'] == true;
    final episode = (room['episode_name'] ?? '').toString();
    final source = (room['source_name'] ?? '').toString();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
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
                    Image.network(
                      pic,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          Container(color: const Color(0xFFEDEFF3)),
                    )
                  else
                    Container(
                      color: const Color(0xFFEDEFF3),
                      child: const Icon(
                        Icons.movie_rounded,
                        color: Color(0xFFB8C0CC),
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
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.black87,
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
                      style: const TextStyle(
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
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 10,
                        backgroundColor: const Color(0xFFEDEFF3),
                        backgroundImage: ownerAvatar.isNotEmpty
                            ? NetworkImage(ownerAvatar)
                            : null,
                        child: ownerAvatar.isEmpty
                            ? const Icon(
                                Icons.person,
                                size: 12,
                                color: Colors.grey,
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
                        child: const Text(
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
                            color: scheme.onSurface.withValues(alpha: 0.62),
                          ),
                        ),
                      ),
                      Text(
                        '$online/$maxUsers',
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurface.withValues(alpha: 0.45),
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

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:idsfun/mobile/reference/models/user_model.dart';
import 'package:idsfun/mobile/reference/page/models/mediakit_video_controller.dart';
import 'package:idsfun/mobile/reference/services/api/ssl_management.dart';
import 'package:idsfun/mobile/reference/services/media_control_service.dart';
import 'package:idsfun/mobile/reference/utils/platform_support.dart';
import 'package:idsfun/mobile/reference/utils/watch_room_events.dart';
import 'package:idsfun/mobile/reference/utils/app_icons.dart';
import 'package:idsfun/mobile/reference/widgets/glass_style.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// 一起看房间页面：内嵌播放器，通过 WebSocket 同步播放状态并发送聊天消息。
class WatchRoomPage extends StatefulWidget {
  final int roomId;
  final String roomName;
  final String? wsUrl;
  final String password;

  /// 房间绑定的影片；从视频详情页进入时可直接复用已解析的播放地址。
  final int? vodId;
  final String vodName;
  final String? playUrl;
  final Map<String, String>? headers;

  const WatchRoomPage({
    super.key,
    required this.roomId,
    required this.roomName,
    this.wsUrl,
    this.password = '',
    this.vodId,
    this.vodName = '',
    this.playUrl,
    this.headers,
  });

  @override
  State<WatchRoomPage> createState() => _WatchRoomPageState();
}

class _WatchRoomPageState extends State<WatchRoomPage> {
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  bool _disposed = false;
  bool _welcomeReceived = false;

  final _messageController = TextEditingController();
  final List<Map<String, dynamic>> _messages = [];
  int _onlineCount = 0;
  String _status = '连接中...';

  // 播放器与同步状态
  MediaKitVideoController? _playerController;
  String? _playerError;
  Duration _lastPlayerPosition = Duration.zero;
  bool _lastPlaying = false;
  bool _applyingRemoteSync = false;
  DateTime? _remoteSyncUntil;
  BoxFit _videoFit = BoxFit.contain;
  String? _playerUrl;
  Map<String, String> _playerHeaders = const <String, String>{};

  // 画中画：Android 复用 media_kit，iOS 临时切到 AVPlayer 并在退出后同步进度。
  final GlobalKey _pipVideoKey = GlobalKey();
  StreamSubscription<bool>? _pipStateSubscription;
  bool _isInPip = false;
  bool _resumeAfterIosPip = false;

  // 播放器界面与视频详情页保持一致：点击切换控制栏，隐藏时保留细进度条。
  bool _showControls = true;
  bool _isFullScreen = false;
  Timer? _controlsTimer;

  @override
  void initState() {
    super.initState();
    _connect();
    _preparePlayer();
    _listenPipState();
  }

  @override
  void dispose() {
    _disposed = true;
    _pipStateSubscription?.cancel();
    if (_isInPip) unawaited(MediaControlService.exitPictureInPicture());
    _subscription?.cancel();
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _controlsTimer?.cancel();
    _closeChannel();
    _playerController?.removeListener(_onPlayerUpdate);
    _playerController?.disposeSafely();
    _messageController.dispose();
    try {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {}
    super.dispose();
  }

  void _closeChannel() {
    final channel = _channel;
    _channel = null;
    if (channel == null) return;
    try {
      channel.sink.close();
    } catch (_) {}
  }

  /// 房间已解散/关闭时停止重连并返回列表，同时刷新房间列表。
  void _leaveClosedRoom(String message) {
    if (_disposed) return;
    _disposed = true;
    _subscription?.cancel();
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _closeChannel();
    notifyWatchRoomChanged();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
    Navigator.of(context).pop();
  }

  bool _isClosedRoomError(Object error) {
    final text = error.toString();
    return text.contains('房间已关闭') ||
        text.contains('房间已解散') ||
        text.contains('房间不存在') ||
        text.contains('房间密码错误或未加入房间');
  }

  // ------------------------------------------------------------ WebSocket

  void _connect() {
    if (_disposed) return;
    _subscription?.cancel();
    _closeChannel();
    _pingTimer?.cancel();

    final user = UserStore().user;
    final token = user?.token ?? '';
    if (token.isEmpty) {
      if (mounted) setState(() => _status = '请先登录');
      return;
    }

    final api = OvoApiManager();
    final userName = user?.nickname ?? user?.username ?? '';
    final url = widget.wsUrl != null && widget.wsUrl!.isNotEmpty
        ? api.completeWatchRoomWsUrl(
            widget.wsUrl!,
            widget.roomId,
            token,
            userName: userName,
            password: widget.password,
          )
        : api.watchRoomWsUrl(
            widget.roomId,
            token,
            userName: userName,
            password: widget.password,
          );

    if (mounted) {
      setState(
        () => _status = _reconnectAttempts > 0 ? '连接中，正在重连...' : '连接中...',
      );
    }

    try {
      final channel = WebSocketChannel.connect(Uri.parse(url));
      _channel = channel;
      _subscription = channel.stream.listen(
        _onMessage,
        onError: (error) {
          if (_disposed) return;
          if (_isClosedRoomError(error)) {
            _leaveClosedRoom('房间已解散或不可进入');
            return;
          }
          if (mounted) setState(() => _status = '连接失败: $error');
          _scheduleReconnect();
        },
        onDone: () {
          if (_disposed) return;
          _scheduleReconnect();
        },
      );
    } catch (e) {
      if (mounted) setState(() => _status = '连接失败: $e');
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed || _reconnectTimer != null) return;
    _reconnectAttempts++;
    if (_reconnectAttempts > 8) {
      if (mounted) setState(() => _status = '连接已断开，请检查网络或重新进入房间');
      return;
    }
    final seconds = (_reconnectAttempts > 5 ? 10 : 2 * _reconnectAttempts)
        .clamp(2, 10);
    if (mounted) {
      setState(() => _status = '连接已断开，$seconds秒后重连');
    }
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      _reconnectTimer = null;
      _connect();
    });
  }

  void _startPing() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _send('ping', const <String, dynamic>{});
    });
  }

  void _onMessage(dynamic raw) {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(raw.toString()) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    final type = data['type']?.toString() ?? '';
    if (!mounted) return;

    switch (type) {
      case 'welcome':
        _reconnectAttempts = 0;
        _welcomeReceived = true;
        _startPing();
        setState(() => _status = '已连接');
        _appendSystem('已进入房间 ${widget.roomName}');
        break;
      case 'online_count':
        final count = data['online_count'] is int
            ? data['online_count'] as int
            : int.tryParse(data['online_count'].toString()) ?? 0;
        setState(() => _onlineCount = count);
        if (count <= 0) {
          // 最后一个成员离开后服务端会自动解散房间，当前客户端也应退出。
          _leaveClosedRoom('房间人数为 0，已自动解散');
        }
        break;
      case 'chat':
        setState(() {
          _messages.add({
            'user': data['user_name']?.toString() ?? '匿名',
            'text': data['message']?.toString() ?? '',
            'mine': data['user_id']?.toString() == UserStore().user?.userId,
          });
        });
        break;
      case 'sync':
        final action = data['action']?.toString() ?? '';
        final seconds = double.tryParse(data['time']?.toString() ?? '') ?? 0.0;
        _appendSystem('${data['user_name'] ?? '成员'} 同步了播放 ($action)');
        _applyRemoteSync(action, seconds);
        break;
      case 'user_join':
        _appendSystem('${data['user_name'] ?? '成员'} 加入了房间');
        break;
      case 'user_leave':
        _appendSystem('${data['user_name'] ?? '成员'} 离开了房间');
        break;
      case 'pong':
        break;
      default:
        if (!_welcomeReceived) _appendSystem(raw.toString());
    }
  }

  void _appendSystem(String text) {
    if (!mounted) return;
    setState(() {
      _messages.add({'user': '系统', 'text': text, 'mine': false});
    });
  }

  void _send(String type, Map<String, dynamic> payload) {
    final channel = _channel;
    if (channel == null) return;
    try {
      channel.sink.add(jsonEncode(<String, dynamic>{'type': type, ...payload}));
    } catch (_) {
      // WebSocket 已断开时由 onDone/onError 触发重连，这里不重复报错。
    }
  }

  void _sendChat() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    _send('chat', {'message': text});
    _messageController.clear();
  }

  // ---------------------------------------------------------------- 播放器

  Future<void> _preparePlayer() async {
    final playUrl = widget.playUrl;
    if (playUrl != null && playUrl.isNotEmpty) {
      await _initPlayer(playUrl, widget.headers);
      return;
    }

    final vodId = widget.vodId ?? 0;
    if (vodId <= 0) {
      if (mounted) {
        setState(() => _playerError = '该房间未绑定影片，请从视频详情页开启一起看');
      }
      return;
    }

    try {
      final api = OvoApiManager();
      final detail = await api.getVideoDetail(vodId);
      final sources = api.parsePlayUrl(
        detail['vod_play_from']?.toString() ?? '',
        detail['vod_play_url']?.toString() ?? '',
      );
      String? rawUrl;
      String? playFrom;
      for (final source in sources) {
        final episodes = (source['episodes'] as List?) ?? const [];
        if (episodes.isNotEmpty) {
          final first = episodes.first;
          if (first is Map) rawUrl = first['url']?.toString();
          playFrom = source['source']?.toString();
          break;
        }
      }
      if (rawUrl == null || rawUrl.isEmpty) {
        throw Exception('该影片暂无可播放地址');
      }

      Map<String, dynamic>? playerInfo;
      final playerList = detail['player_list'];
      if (playerList is List && playFrom != null) {
        for (final item in playerList) {
          if (item is Map<String, dynamic> &&
              item['player']?.toString() == playFrom) {
            playerInfo = item;
            break;
          }
        }
      }

      final headers = <String, String>{};
      if (widget.headers != null) headers.addAll(widget.headers!);
      final referer = playerInfo?['referer']?.toString() ?? '';
      if (referer.isNotEmpty) headers.putIfAbsent('Referer', () => referer);

      // 只有播放器配置了解析接口且 ps=1 时后端才下发 type=json / url。
      // 普通直链直接交给播放器，不请求任何解析接口。
      final parseApi = playerInfo?['url']?.toString() ?? '';
      final needsParse =
          playerInfo != null &&
          playerInfo['type']?.toString() == 'json' &&
          parseApi.isNotEmpty;

      String realUrl = rawUrl;
      if (!_looksLikeMedia(rawUrl) && needsParse) {
        final parsed = await api.get(
          '/v1/parse',
          queryParameters: {'url': rawUrl},
        );
        if (parsed is Map) {
          final candidate = parsed['url']?.toString() ?? '';
          if (candidate.isNotEmpty) realUrl = candidate;
        }
      }
      await _initPlayer(realUrl, headers);
    } catch (e) {
      if (mounted) setState(() => _playerError = '加载播放地址失败: $e');
    }
  }

  bool _looksLikeMedia(String url) {
    final lower = url.toLowerCase().split('?').first;
    return lower.endsWith('.mp4') ||
        lower.endsWith('.m3u8') ||
        lower.endsWith('.flv') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.webm');
  }

  Future<void> _initPlayer(String url, Map<String, String>? headers) async {
    final requestHeaders = <String, String>{};
    if (headers != null) requestHeaders.addAll(headers);
    requestHeaders.putIfAbsent(
      'User-Agent',
      () => 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:138.0) Gecko/20100101 Firefox/138.0',
    );
    _playerUrl = url;
    _playerHeaders = Map<String, String>.from(requestHeaders);

    final controller = MediaKitVideoController();
    try {
      await controller.open(url, headers: requestHeaders);
    } catch (e) {
      await controller.disposeSafely();
      if (mounted) setState(() => _playerError = '播放器初始化失败: $e');
      return;
    }
    if (_disposed || !mounted) {
      await controller.disposeSafely();
      return;
    }

    controller.addListener(_onPlayerUpdate);
    setState(() {
      _playerController = controller;
      _playerError = null;
      _lastPlayerPosition = controller.value.position;
      _lastPlaying = controller.value.isPlaying;
    });
  }

  /// 本地播放状态变化 -> 广播给房间其他人。
  void _onPlayerUpdate() {
    final controller = _playerController;
    if (controller == null || !controller.value.isInitialized) return;
    final remoteUntil = _remoteSyncUntil;
    if (_applyingRemoteSync ||
        (remoteUntil != null && DateTime.now().isBefore(remoteUntil))) {
      return;
    }

    final value = controller.value;
    if (value.isPlaying != _lastPlaying) {
      _lastPlaying = value.isPlaying;
      _lastPlayerPosition = value.position;
      _send('sync', {
        'action': value.isPlaying ? 'play' : 'pause',
        'time': value.position.inSeconds.toDouble(),
      });
      return;
    }

    final delta =
        value.position.inMilliseconds - _lastPlayerPosition.inMilliseconds;
    if (delta.abs() >= 2500) {
      _lastPlayerPosition = value.position;
      _send('sync', {
        'action': 'seek',
        'time': value.position.inSeconds.toDouble(),
      });
    } else if (delta >= 0) {
      _lastPlayerPosition = value.position;
    }
  }

  /// 收到远端同步指令后控制本地播放器，并短暂抑制回环广播。
  Future<void> _applyRemoteSync(String action, double seconds) async {
    final controller = _playerController;
    if (controller == null || !controller.value.isInitialized) return;
    _applyingRemoteSync = true;
    _remoteSyncUntil = DateTime.now().add(const Duration(milliseconds: 1500));
    try {
      if (action == 'seek') {
        await controller.seekTo(
          Duration(milliseconds: (seconds * 1000).round()),
        );
      } else if (action == 'play') {
        await controller.play();
      } else if (action == 'pause') {
        await controller.pause();
      }
      _lastPlayerPosition = controller.value.position;
      _lastPlaying = controller.value.isPlaying;
    } catch (_) {
      // 忽略播放器状态竞争导致的异常，同步下一帧会继续生效。
    } finally {
      _applyingRemoteSync = false;
    }
  }

  Future<void> _togglePlay() async {
    final controller = _playerController;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await controller.play();
    }
  }

  /// 手动同步按钮：带上播放器的真实进度。
  void _sync(String action) {
    final controller = _playerController;
    final seconds = controller != null && controller.value.isInitialized
        ? controller.value.position.inSeconds.toDouble()
        : 0.0;
    _send('sync', {'action': action, 'time': seconds});
  }

  Future<void> _toggleFullScreen() async {
    final next = !_isFullScreen;
    if (!mounted) return;
    setState(() => _isFullScreen = next);
    try {
      await SystemChrome.setPreferredOrientations(
        next
            ? const [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : DeviceOrientation.values,
      );
      await SystemChrome.setEnabledSystemUIMode(
        next ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    } catch (_) {}
  }

  void _showControlsTemporarily() {
    if (!mounted) return;
    setState(() => _showControls = true);
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || _isFullScreen) return;
      setState(() => _showControls = false);
    });
  }

  void _listenPipState() {
    _pipStateSubscription = MediaControlService.pipStateChanges.listen((inPip) async {
      if (_disposed || !mounted || _isInPip == inPip) return;
      setState(() => _isInPip = inPip);
      if (!MediaControlService.isIOS) return;

      final controller = _playerController;
      if (controller == null || !controller.value.isInitialized) return;
      final previousSync = _applyingRemoteSync;
      _applyingRemoteSync = true;
      try {
        if (inPip) {
          _resumeAfterIosPip = controller.value.isPlaying;
          await controller.pause();
          return;
        }
        final position =
            await MediaControlService.currentPictureInPicturePosition();
        if (_disposed || !mounted) return;
        final active = _playerController;
        if (active == null || !active.value.isInitialized) return;
        if (position > Duration.zero) await active.seekTo(position);
        if (_resumeAfterIosPip) await active.play();
        _resumeAfterIosPip = false;
      } finally {
        _applyingRemoteSync = previousSync;
      }
    });
  }

  List<num>? _pipSourceRect() {
    final box = _pipVideoKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final offset = box.localToGlobal(Offset.zero);
    final scale = MediaQuery.of(context).devicePixelRatio;
    return <num>[
      offset.dx * scale,
      offset.dy * scale,
      box.size.width * scale,
      box.size.height * scale,
    ];
  }

  Future<void> _enterPip() async {
    if (!isMobilePlatform) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('桌面端暂不支持画中画')),
        );
      }
      return;
    }
    final controller = _playerController;
    if (controller == null || !controller.value.isInitialized) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('请先开始播放')));
      }
      return;
    }
    if (!await MediaControlService.supportsPictureInPicture()) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('设备或系统不支持画中画')));
      }
      return;
    }
    if (!controller.value.isPlaying) await controller.play();
    try {
      await MediaControlService.enterPictureInPicture(
        url: _playerUrl,
        headers: _playerHeaders,
        position: controller.value.position,
        aspectRatio: controller.value.aspectRatio,
        sourceRect: _pipSourceRect(),
        speed: controller.value.playbackSpeed,
      );
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('进入画中画失败: ${e.message ?? e.code}')),
        );
      }
    }
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  // ------------------------------------------------------------------- UI

  Widget _buildPlayerArea() {
    final controller = _playerController;
    return LayoutBuilder(
      builder: (context, _) {
        final player = Container(
          key: _pipVideoKey,
          color: Colors.black,
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              if (controller != null)
                Positioned.fill(child: controller.buildView(fit: _videoFit))
              else
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      _playerError ?? '正在加载影片...',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              if (!_isInPip)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _showControlsTemporarily,
                  ),
                ),
              if (controller != null && _showControls && !_isInPip)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: _buildPlayerTopBar(),
                ),
              if (controller != null && _showControls && !_isInPip)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _buildPlayerBottomBar(),
                ),
              if (controller != null && !_showControls && !_isInPip)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: ValueListenableBuilder<PlayerValue>(
                    valueListenable: controller,
                    builder: (_, value, _) {
                      final progress = value.duration.inMilliseconds > 0
                          ? value.position.inMilliseconds /
                                value.duration.inMilliseconds
                          : 0.0;
                      return LinearProgressIndicator(
                        value: progress,
                        backgroundColor: Colors.black.withValues(alpha: 0.15),
                        minHeight: 3,
                      );
                    },
                  ),
                ),
            ],
          ),
        );

        if (_isFullScreen) return player;
        return SizedBox(height: 240, width: double.infinity, child: player);
      },
    );
  }

  Widget _buildPlayerTopBar() {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () {
              if (_isFullScreen) {
                _toggleFullScreen();
              } else {
                Navigator.of(context).pop();
              }
            },
            splashRadius: 22,
          ),
          Expanded(
            child: Text(
              widget.roomName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(AppIcons.play, size: 22, color: Colors.white),
            tooltip: '同步播放',
            onPressed: () => _sync('play'),
            splashRadius: 22,
          ),
          IconButton(
            icon: const Icon(AppIcons.pause, size: 22, color: Colors.white),
            tooltip: '同步暂停',
            onPressed: () => _sync('pause'),
            splashRadius: 22,
          ),
          IconButton(
            icon: const Icon(AppIcons.pip, size: 24, color: Colors.white),
            tooltip: '画中画',
            onPressed: _enterPip,
            splashRadius: 22,
          ),
          if (isLandscape)
            PopupMenuButton<BoxFit>(
              icon: const Icon(Icons.aspect_ratio, color: Colors.white),
              tooltip: '画面比例',
              color: const Color(0xFF202020),
              onSelected: (fit) => setState(() => _videoFit = fit),
              itemBuilder: (_) => [
                PopupMenuItem(value: BoxFit.contain, child: Text('适应')),
                PopupMenuItem(value: BoxFit.cover, child: Text('填充')),
                PopupMenuItem(value: BoxFit.fill, child: Text('拉伸')),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildPlayerBottomBar() {
    final controller = _playerController;
    if (controller == null) return const SizedBox.shrink();
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    return ValueListenableBuilder<PlayerValue>(
      valueListenable: controller,
      builder: (context, value, child) {
        final progress = value.duration.inMilliseconds > 0
            ? value.position.inMilliseconds / value.duration.inMilliseconds
            : 0.0;
        final bar = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
            ),
          ),
          child: Row(
            children: [
              IconButton(
                icon: Icon(
                  value.isPlaying ? AppIcons.pause : AppIcons.play,
                  size: 20,
                  color: Colors.white,
                ),
                onPressed: _togglePlay,
                splashRadius: 22,
              ),
              Text(
                _formatDuration(value.position),
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 12,
                    ),
                  ),
                  child: Slider(
                    value: progress.clamp(0.0, 1.0),
                    onChanged: (v) {
                      final seekTo = (value.duration.inMilliseconds * v)
                          .toInt();
                      controller.seekTo(Duration(milliseconds: seekTo));
                    },
                    activeColor: Theme.of(context).colorScheme.primary,
                    inactiveColor: Colors.white24,
                  ),
                ),
              ),
              Text(
                _formatDuration(value.duration),
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              IconButton(
                icon: Icon(
                  _isFullScreen ? AppIcons.fullscreenExit : AppIcons.fullscreen,
                  size: isLandscape ? 20 : 24,
                  color: Colors.white,
                ),
                tooltip: _isFullScreen ? '退出全屏' : '全屏',
                onPressed: _toggleFullScreen,
                splashRadius: 22,
              ),
            ],
          ),
        );
        return bar;
      },
    );
  }

  Widget _buildChatPanel() {
    return GlassContainer(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      borderRadius: 16,
      child: Row(
        children: [
          Icon(Icons.people, size: 16, color: Colors.grey[600]),
          const SizedBox(width: 6),
          Text('在线 $_onlineCount 人', style: TextStyle(color: Colors.grey[700])),
          const Spacer(),
          Text(
            _status,
            style: TextStyle(color: Colors.grey[600], fontSize: 12),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = _buildPlayerArea();
    if (_isFullScreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(child: player),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.roomName)),
      body: Column(
        children: [
          player,
          _buildChatPanel(),
          Expanded(
            child: _messages.isEmpty
                ? const Center(child: Text('暂无消息，和大家一起看吧'))
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      final mine = msg['mine'] == true;
                      return Align(
                        alignment: mine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: GlassContainer(
                          borderRadius: 12,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          color: mine
                              ? Colors.blue.withValues(alpha: 0.18)
                              : null,
                          child: Text('${msg['user']}: ${msg['text']}'),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      decoration: const InputDecoration(
                        hintText: '说点什么...',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _sendChat(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(onPressed: _sendChat, child: const Text('发送')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

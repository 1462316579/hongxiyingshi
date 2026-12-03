import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/api/mobile_api.dart';
import '../core/format.dart';
import '../core/models/json_utils.dart';
import '../core/models/video.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';

/// 一起看房间：内嵌播放器、播放/暂停/进度同步和实时聊天。
class WatchRoomPage extends StatefulWidget {
  const WatchRoomPage({
    super.key,
    required this.roomId,
    required this.roomName,
    required this.vodId,
    this.vodName = '',
    this.wsUrl = '',
    this.password = '',
    this.initialSourceIndex = 0,
    this.initialEpisodeIndex = 0,
  });

  final int roomId;
  final String roomName;
  final int vodId;
  final String vodName;
  final String wsUrl;
  final String password;
  final int initialSourceIndex;
  final int initialEpisodeIndex;

  @override
  State<WatchRoomPage> createState() => _WatchRoomPageState();
}

class _WatchRoomPageState extends State<WatchRoomPage> {
  final MobileApi _api = MobileApi.instance;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _messageScrollController = ScrollController();
  final List<Map<String, dynamic>> _messages = [];

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  Timer? _controlsTimer;
  int _reconnectAttempts = 0;
  int _onlineCount = 0;
  String _status = '连接中…';
  bool _welcomeReceived = false;
  bool _disposed = false;

  VideoPlayerController? _player;
  bool _playerLoading = true;
  String? _playerError;
  Duration _lastPlayerPosition = Duration.zero;
  bool _lastPlaying = false;
  bool _applyingRemoteSync = false;
  DateTime? _remoteSyncUntil;
  bool _showControls = true;
  bool _fullscreen = false;

  @override
  void initState() {
    super.initState();
    _connect();
    _preparePlayer();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _controlsTimer?.cancel();
    _closeChannel();
    _player?.removeListener(_onPlayerUpdate);
    _player?.dispose();
    _messageController.dispose();
    _messageScrollController.dispose();
    if (_fullscreen) _restoreSystemUi();
    super.dispose();
  }

  // ------------------------------------------------------------- WebSocket

  Uri _webSocketUri() {
    final apiUri = Uri.parse(_api.baseUrl);
    Uri uri;
    if (widget.wsUrl.isNotEmpty) {
      final parsed = Uri.parse(widget.wsUrl);
      uri = parsed.hasScheme ? parsed : apiUri.resolve(widget.wsUrl);
    } else {
      final basePath = apiUri.path.replaceAll(RegExp(r'/+$'), '');
      uri = apiUri.replace(path: '$basePath/v1/watch/ws');
    }
    final scheme = switch (uri.scheme) {
      'https' || 'wss' => 'wss',
      _ => 'ws',
    };
    return uri.replace(
      scheme: scheme,
      queryParameters: {
        ...uri.queryParameters,
        'room_id': '${widget.roomId}',
        'token': Session.instance.token ?? '',
        'user_name': Session.instance.user?.displayName ?? '',
        if (widget.password.isNotEmpty) 'password': widget.password,
      },
    );
  }

  void _connect() {
    if (_disposed) return;
    _subscription?.cancel();
    _closeChannel();
    _pingTimer?.cancel();
    final token = Session.instance.token;
    if (token == null || token.isEmpty) {
      if (mounted) setState(() => _status = '登录状态已失效');
      return;
    }
    if (mounted) {
      setState(() {
        _status = _reconnectAttempts > 0 ? '正在重连…' : '连接中…';
      });
    }
    try {
      final channel = WebSocketChannel.connect(_webSocketUri());
      _channel = channel;
      _subscription = channel.stream.listen(
        _onMessage,
        onError: (Object error) {
          if (_disposed) return;
          if (mounted) setState(() => _status = '连接失败：$error');
          if (!_isClosedRoomError(error)) _scheduleReconnect();
        },
        onDone: () {
          if (_disposed) return;
          _scheduleReconnect();
        },
      );
    } catch (error) {
      if (mounted) setState(() => _status = '连接失败：$error');
      _scheduleReconnect();
    }
  }

  bool _isClosedRoomError(Object error) {
    final text = error.toString();
    return text.contains('房间已关闭') ||
        text.contains('房间已解散') ||
        text.contains('房间不存在') ||
        text.contains('房间密码错误');
  }

  void _scheduleReconnect() {
    if (_disposed || _reconnectTimer != null) return;
    _welcomeReceived = false;
    _reconnectAttempts++;
    if (_reconnectAttempts > 8) {
      if (mounted) setState(() => _status = '连接已断开，请检查网络或重新进入房间');
      return;
    }
    final seconds = (_reconnectAttempts * 2).clamp(2, 10);
    if (mounted) setState(() => _status = '连接已断开，$seconds 秒后重连');
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      _reconnectTimer = null;
      _connect();
    });
  }

  void _closeChannel() {
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      try {
        unawaited(channel.sink.close());
      } catch (_) {}
    }
  }

  void _startPing() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _send('ping', const {});
    });
  }

  void _onMessage(dynamic raw) {
    final Map<String, dynamic> data;
    try {
      data = asMap(jsonDecode(raw.toString()));
    } catch (_) {
      return;
    }
    if (!mounted || data.isEmpty) return;
    switch (asString(data['type'])) {
      case 'welcome':
        final reconnecting = _reconnectAttempts > 0;
        _reconnectAttempts = 0;
        _welcomeReceived = true;
        _startPing();
        setState(() => _status = '已连接');
        _appendSystem(
          reconnecting ? '已重新连接房间' : '已进入房间 ${widget.roomName}',
        );
      case 'online_count':
        setState(() => _onlineCount = asInt(data['online_count']));
      case 'chat':
        setState(() {
          _messages.add({
            'user': asString(data['user_name'], '匿名'),
            'text': asString(data['message']),
            'mine':
                asInt(data['user_id']) == (Session.instance.user?.id ?? -1),
            'system': false,
          });
        });
        _scrollMessagesToBottom();
      case 'sync':
        _appendSystem(
          '${asString(data['user_name'], '成员')} 同步了播放',
        );
        _applyRemoteSync(
          asString(data['action']),
          asDouble(data['time']),
        );
      case 'user_join':
        _appendSystem('${asString(data['user_name'], '成员')} 加入了房间');
      case 'user_leave':
        _appendSystem('${asString(data['user_name'], '成员')} 离开了房间');
      case 'pong':
        break;
      default:
        if (!_welcomeReceived) _appendSystem(raw.toString());
    }
  }

  void _appendSystem(String text) {
    if (!mounted) return;
    setState(() {
      _messages.add({
        'user': '系统',
        'text': text,
        'mine': false,
        'system': true,
      });
    });
    _scrollMessagesToBottom();
  }

  void _scrollMessagesToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_messageScrollController.hasClients) return;
      _messageScrollController.animateTo(
        _messageScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _send(String type, Map<String, dynamic> payload) {
    final channel = _channel;
    if (channel == null) return;
    try {
      channel.sink.add(jsonEncode({'type': type, ...payload}));
    } catch (_) {}
  }

  void _sendChat() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    if (text.length > 500) {
      showGlassMessage(context, '消息不能超过 500 个字符');
      return;
    }
    _send('chat', {'message': text});
    _messageController.clear();
  }

  // ---------------------------------------------------------------- 播放器

  Future<String?> _resolve(PlaySource source, String raw) async {
    final value = raw.trim().replaceAll(r'\/', '/');
    if (value.isEmpty) return null;
    final lower = value.toLowerCase();
    final needsParse =
        source.needsParse ||
        lower.contains('player-code-') ||
        lower.startsWith('section:') ||
        lower.startsWith('cycani_section:');
    if (!needsParse) return value;
    return _api.resolvePlayUrl(
      value,
      customParseUrl: source.needsParse ? source.parseUrl : null,
    );
  }

  Future<void> _preparePlayer() async {
    if (widget.vodId <= 0) {
      setState(() {
        _playerLoading = false;
        _playerError = '该房间未绑定影片';
      });
      return;
    }
    try {
      final detail = await _api.fetchDetail(widget.vodId);
      if (detail.playSources.isEmpty) throw Exception('该影片暂无播放源');
      final sourceIndex = widget.initialSourceIndex.clamp(
        0,
        detail.playSources.length - 1,
      );
      final source = detail.playSources[sourceIndex];
      if (source.episodes.isEmpty) throw Exception('该线路暂无剧集');
      final episodeIndex = widget.initialEpisodeIndex.clamp(
        0,
        source.episodes.length - 1,
      );
      final resolved = await _resolve(
        source,
        source.episodes[episodeIndex].url,
      );
      if (resolved == null || resolved.isEmpty) throw Exception('播放地址解析失败');
      if (!mounted || _disposed) return;

      final controller = VideoPlayerController.networkUrl(
        Uri.parse(resolved),
        httpHeaders: {
          if (source.referer.isNotEmpty) 'Referer': source.referer,
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
        },
      );
      await controller.initialize();
      if (!mounted || _disposed) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onPlayerUpdate);
      setState(() {
        _player = controller;
        _playerLoading = false;
        _playerError = null;
        _lastPlayerPosition = controller.value.position;
      });
      // 自动播放不广播，避免新成员加入时打断其他成员当前播放。
      _remoteSyncUntil = DateTime.now().add(const Duration(seconds: 2));
      await controller.play();
      _lastPlaying = controller.value.isPlaying;
      _lastPlayerPosition = controller.value.position;
      _scheduleHideControls();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _playerLoading = false;
        _playerError = '加载影片失败：$error';
      });
    }
  }

  void _onPlayerUpdate() {
    final controller = _player;
    if (controller == null || !controller.value.isInitialized || !mounted) {
      return;
    }
    final value = controller.value;
    if (_applyingRemoteSync ||
        (_remoteSyncUntil != null &&
            DateTime.now().isBefore(_remoteSyncUntil!))) {
      _lastPlayerPosition = value.position;
      _lastPlaying = value.isPlaying;
      return;
    }
    if (value.isPlaying != _lastPlaying) {
      _lastPlaying = value.isPlaying;
      _lastPlayerPosition = value.position;
      _send('sync', {
        'action': value.isPlaying ? 'play' : 'pause',
        'time': value.position.inMilliseconds / 1000,
      });
      return;
    }
    final delta =
        value.position.inMilliseconds - _lastPlayerPosition.inMilliseconds;
    if (delta.abs() >= 2500) {
      _send('sync', {
        'action': 'seek',
        'time': value.position.inMilliseconds / 1000,
      });
    }
    if (delta >= 0 || delta.abs() >= 2500) {
      _lastPlayerPosition = value.position;
    }
  }

  Future<void> _applyRemoteSync(String action, double seconds) async {
    final controller = _player;
    if (controller == null || !controller.value.isInitialized) return;
    _applyingRemoteSync = true;
    _remoteSyncUntil = DateTime.now().add(const Duration(milliseconds: 1600));
    try {
      final target = Duration(milliseconds: (seconds * 1000).round());
      if (action == 'seek' ||
          (controller.value.position - target).abs() >
              const Duration(seconds: 2)) {
        await controller.seekTo(target);
      }
      if (action == 'play') {
        await controller.play();
      } else if (action == 'pause') {
        await controller.pause();
      }
      _lastPlayerPosition = controller.value.position;
      _lastPlaying = controller.value.isPlaying;
    } catch (_) {
      // 播放器状态竞争时等待下一次同步。
    } finally {
      _applyingRemoteSync = false;
    }
  }

  Future<void> _togglePlay() async {
    final controller = _player;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      if (controller.value.duration > Duration.zero &&
          controller.value.position >= controller.value.duration) {
        await controller.seekTo(Duration.zero);
      }
      await controller.play();
    }
    _showControlsTemporarily();
  }

  void _syncNow() {
    final controller = _player;
    if (controller == null || !controller.value.isInitialized) return;
    _send('sync', {
      'action': 'seek',
      'time': controller.value.position.inMilliseconds / 1000,
    });
    showGlassMessage(context, '已向房间成员同步当前进度');
  }

  Future<void> _toggleFullscreen() async {
    final next = !_fullscreen;
    setState(() => _fullscreen = next);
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

  void _restoreSystemUi() {
    try {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {}
  }

  void _showControlsTemporarily() {
    if (!mounted) return;
    setState(() => _showControls = true);
    _scheduleHideControls();
  }

  void _scheduleHideControls() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted || !(_player?.value.isPlaying ?? false)) return;
      setState(() => _showControls = false);
    });
  }

  // -------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final player = _buildPlayer();
    if (_fullscreen) {
      return Scaffold(backgroundColor: Colors.black, body: SafeArea(child: player));
    }
    return GlassScaffold(
      child: Column(
        children: [
          AspectRatio(aspectRatio: 16 / 9, child: player),
          _buildConnectionBar(),
          Expanded(
            child: _messages.isEmpty
                ? const Center(
                    child: Text(
                      '暂无消息，和大家一起看吧',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: GlassPalette.inkFaint,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _messageScrollController,
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) =>
                        _buildMessage(_messages[index]),
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: GlassTextField(
                      controller: _messageController,
                      hintText: '说点什么…',
                      icon: Icons.chat_bubble_outline_rounded,
                      onSubmitted: (_) => _sendChat(),
                    ),
                  ),
                  const SizedBox(width: 9),
                  GlassIconButton(
                    icon: Icons.send_rounded,
                    size: 46,
                    iconSize: 19,
                    onTap: _sendChat,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayer() {
    final controller = _player;
    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (controller != null && controller.value.isInitialized)
            Center(
              child: AspectRatio(
                aspectRatio: controller.value.aspectRatio > 0
                    ? controller.value.aspectRatio
                    : 16 / 9,
                child: VideoPlayer(controller),
              ),
            )
          else
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _playerLoading
                    ? const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(strokeWidth: 2),
                          SizedBox(height: 12),
                          Text(
                            '正在加载房间影片…',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        _playerError ?? '影片暂不可用',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                        ),
                      ),
              ),
            ),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _showControlsTemporarily,
            ),
          ),
          if (_showControls && controller != null) ...[
            Positioned(top: 0, left: 0, right: 0, child: _buildPlayerTopBar()),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: _buildPlayerBottomBar(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPlayerTopBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.75), Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: () {
              if (_fullscreen) {
                _toggleFullscreen();
              } else {
                Navigator.of(context).maybePop();
              }
            },
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.roomName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  widget.vodName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 10),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '同步当前进度',
            icon: const Icon(Icons.sync_rounded, color: Colors.white),
            onPressed: _syncNow,
          ),
          IconButton(
            tooltip: _fullscreen ? '退出全屏' : '全屏',
            icon: Icon(
              _fullscreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
              color: Colors.white,
            ),
            onPressed: _toggleFullscreen,
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerBottomBar() {
    final controller = _player!;
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final duration = value.duration;
        final progress = duration.inMilliseconds > 0
            ? (value.position.inMilliseconds / duration.inMilliseconds).clamp(
                0.0,
                1.0,
              )
            : 0.0;
        return Container(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 2),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Colors.black.withValues(alpha: 0.78), Colors.transparent],
            ),
          ),
          child: Row(
            children: [
              IconButton(
                icon: Icon(
                  value.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  color: Colors.white,
                ),
                onPressed: _togglePlay,
              ),
              Text(
                formatDuration(value.position),
                style: const TextStyle(color: Colors.white, fontSize: 10.5),
              ),
              Expanded(
                child: Slider(
                  value: progress,
                  onChanged: duration > Duration.zero
                      ? (value) {
                          controller.seekTo(
                            Duration(
                              milliseconds:
                                  (duration.inMilliseconds * value).round(),
                            ),
                          );
                        }
                      : null,
                ),
              ),
              Text(
                formatDuration(duration),
                style: const TextStyle(color: Colors.white70, fontSize: 10.5),
              ),
              const SizedBox(width: 8),
            ],
          ),
        );
      },
    );
  }

  Widget _buildConnectionBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Row(
        children: [
          const Icon(
            Icons.people_alt_rounded,
            size: 16,
            color: GlassPalette.mint,
          ),
          const SizedBox(width: 6),
          Text(
            '在线 $_onlineCount 人',
            style: const TextStyle(fontSize: 11.5, color: GlassPalette.inkSoft),
          ),
          const SizedBox(width: 8),
          Text(
            '房间号 ${widget.roomId}',
            style: const TextStyle(fontSize: 10.5, color: GlassPalette.inkFaint),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              _status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: _status == '已连接'
                    ? GlassPalette.mint
                    : GlassPalette.amber,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage(Map<String, dynamic> message) {
    if (message['system'] == true) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Center(
          child: Text(
            asString(message['text']),
            style: const TextStyle(
              fontSize: 10.5,
              color: GlassPalette.inkFaint,
            ),
          ),
        ),
      );
    }
    final mine = message['mine'] == true;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.76,
        ),
        child: LiquidGlass(
          radius: 15,
          blur: 0,
          shadow: false,
          margin: const EdgeInsets.only(bottom: 8),
          tint: mine
              ? GlassPalette.accent.withValues(alpha: 0.17)
              : GlassPalette.glassFill,
          borderColor: mine
              ? GlassPalette.accent.withValues(alpha: 0.25)
              : GlassPalette.glassBorderSoft,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mine ? '我' : asString(message['user'], '匿名'),
                style: TextStyle(
                  fontSize: 10,
                  color: mine ? GlassPalette.accent : GlassPalette.inkFaint,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                asString(message['text']),
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: GlassPalette.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

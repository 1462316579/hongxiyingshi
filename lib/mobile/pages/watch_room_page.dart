import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/models/video.dart';
import '../core/session.dart';
import '../utils/sniff_webview.dart';
import '../reference/page/models/vlc_video_controller.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import 'search_page.dart';

class WatchRoomPage extends StatefulWidget {
  const WatchRoomPage({
    super.key,
    required this.roomId,
    required this.roomName,
    this.vodId = 0,
    this.vodName = '',
    this.wsUrl = '',
    this.tcpHost = '',
    this.tcpPort = 0,
    this.password = '',
    this.playUrl,
    this.playHeaders,
    this.initialSourceIndex = 0,
    this.initialEpisodeIndex = 0,
  });

  final int roomId;
  final String roomName;
  final int vodId;
  final String vodName;
  final String wsUrl;
  final String tcpHost;
  final int tcpPort;
  final String password;
  final String? playUrl;
  /// 房间记录里的复用请求头（Referer/Cookie 等）。
  final Map<String, String>? playHeaders;
  final int initialSourceIndex;
  final int initialEpisodeIndex;

  @override
  State<WatchRoomPage> createState() => _WatchRoomPageState();
}

class _WatchRoomPageState extends State<WatchRoomPage> {
  final MobileApi _api = MobileApi.instance;
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _msgScroll = ScrollController();
  final List<Map<String, dynamic>> _messages = [];

  WebSocket? _socket;
  StreamSubscription<dynamic>? _sub;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  Timer? _hideControlsTimer;
  Timer? _syncTimer;
  int _reconnectAttempts = 0;
  bool _welcomeReceived = false;
  bool _disposed = false;
  int _onlineCount = 0;
  String _status = '连接中…';

  VlcVideoController? _player;
  bool _playerLoading = true;
  String? _playerError;
  bool _showControls = true;
  bool _fullscreen = false;
  bool _applyingRemote = false;
  DateTime? _remoteUntil;
  Duration _lastPos = Duration.zero;
  bool _lastPlaying = false;
  bool _isHost = false;
  final Map<String, String> _roomHeaders = <String, String>{};

  bool _danmakuOn = true;
  final List<Map<String, dynamic>> _danmakuQueue = [];
  String? _replyToName;

  @override
  void initState() {
    super.initState();
    _roomHeaders.addAll(widget.playHeaders ?? const <String, String>{});
    _connect();
    _initPlayer();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _hideControlsTimer?.cancel();
    _syncTimer?.cancel();
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
    _player?.removeListener(_onPlayerUpdate);
    _player?.disposeSafely();
    _msgCtrl.dispose();
    _msgScroll.dispose();
    if (_fullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
    super.dispose();
  }

  String _wsUrl() {
    final base = Uri.parse(_api.baseUrl);
    final scheme = base.scheme == 'https' ? 'wss' : 'ws';
    final port = base.hasPort ? ':${base.port}' : '';
    final path = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    return '$scheme://${base.host}$port$path/v1/watch/ws';
  }

  Future<void> _connect() async {
    if (_disposed) return;
    _sub?.cancel();
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
    _pingTimer?.cancel();
    final token = Session.instance.token;
    if (token == null || token.isEmpty) {
      if (mounted) setState(() => _status = '未登录');
      return;
    }
    if (mounted)
      setState(() => _status = _reconnectAttempts > 0 ? '正在重连…' : '连接中…');
    try {
      final ws = await WebSocket.connect(_wsUrl())
          .timeout(const Duration(seconds: 8));
      if (_disposed) {
        ws.close();
        return;
      }
      _socket = ws;
      _sub = ws.listen(
        (data) {
          final text = data is List<int>
              ? utf8.decode(data, allowMalformed: true)
              : data.toString();
          for (final line in text.split('\n')) {
            final t = line.trim();
            if (t.isNotEmpty) _onMsg(t);
          }
        },
        onError: (_) {
          if (!_disposed && mounted) {
            setState(() => _status = '连接失败');
            _scheduleReconnect();
          }
        },
        onDone: () {
          if (!_disposed) _scheduleReconnect();
        },
        cancelOnError: true,
      );
      ws.add(
        jsonEncode({
          'type': 'auth',
          'room_id': widget.roomId,
          'token': token,
          'user_name': Session.instance.user?.displayName ?? '',
          'password': widget.password,
        }),
      );
    } catch (_) {
      if (mounted) setState(() => _status = '连接失败');
      _scheduleReconnect();
    }
  }

  bool _closedErr(Object e) {
    final t = e.toString();
    return t.contains('房间') ||
        t.contains('未登录') ||
        t.contains('密码') ||
        t.contains('401') ||
        t.contains('403');
  }

  void _scheduleReconnect() {
    if (_disposed || _reconnectTimer != null) return;
    _reconnectAttempts++;
    if (!_welcomeReceived && _reconnectAttempts > 3) {
      if (mounted) setState(() => _status = '连接失败，请重新进入房间');
      return;
    }
    if (_reconnectAttempts > 8) {
      if (mounted) setState(() => _status = '连接已断开，请重新进入房间');
      return;
    }
    final sec = (_reconnectAttempts * 2).clamp(2, 10);
    if (mounted) setState(() => _status = '连接已断开，$sec 秒后重连');
    _reconnectTimer = Timer(Duration(seconds: sec), () {
      _reconnectTimer = null;
      _connect();
    });
  }

  void _send(String type, Map<String, dynamic> payload) {
    final s = _socket;
    if (s == null) return;
    if (!_isHost && (type == 'sync' || type == 'change')) return;
    try {
      s.add(jsonEncode({'type': type, ...payload}));
    } catch (_) {}
  }

  void _onMsg(String raw) {
    Map<String, dynamic> data;
    try {
      data = asMap(jsonDecode(raw));
    } catch (_) {
      return;
    }
    if (!mounted || data.isEmpty) return;
    switch (asString(data['type'])) {
      case 'welcome':
        final reconnecting = _reconnectAttempts > 0;
        _reconnectAttempts = 0;
        _welcomeReceived = true;
        _isHost = data['is_creator'] == true || asInt(data['is_creator']) == 1;
        _pingTimer?.cancel();
        _pingTimer = Timer.periodic(
          const Duration(seconds: 20),
          (_) => _send('ping', const {}),
        );
        _syncTimer?.cancel();
        if (_isHost) {
          _syncTimer = Timer.periodic(
            const Duration(seconds: 5),
            (_) => _syncNow(),
          );
        }
        setState(() => _status = '已连接');
        _sys(reconnecting ? '已重新连接房间' : '已进入房间 ${widget.roomName}');
        if (!_isHost) _sys('当前为观看模式，播放进度将跟随房主');
      case 'online_count':
        setState(() => _onlineCount = asInt(data['online_count']));
      case 'chat':
        final uid = asInt(data['user_id']);
        final mine = uid == (Session.instance.user?.id ?? -999999);
        if (mine) break;
        final msg = {
          'user': asString(data['user_name'], '匿名'),
          'text': asString(data['message']),
          'mine': false,
          'system': false,
        };
        setState(() {
          _messages.add(msg);
          if (_danmakuOn) {
            _danmakuQueue.add(msg);
            if (_danmakuQueue.length > 30)
              _danmakuQueue.removeRange(0, _danmakuQueue.length - 30);
          }
        });
        _scrollBottom();
      case 'sync':
        _applyRemote(asString(data['action']), asDouble(data['time']));
      case 'snapshot':
        final a = asString(data['action']);
        if (a.isNotEmpty) _applyRemote(a, asDouble(data['time']));
      case 'user_join':
        _sys('${asString(data['user_name'], '成员')} 加入了房间');
      case 'user_leave':
        _sys('${asString(data['user_name'], '成员')} 离开了房间');
      case 'ping':
        _send('pong', const {});
      case 'error':
        final msg = asString(data['msg'], '连接错误');
        if (_closedErr(msg)) {
          if (mounted) setState(() => _status = msg);
          _reconnectAttempts = 99;
          try {
            _socket?.close();
          } catch (_) {}
        } else if (_welcomeReceived) {
          showGlassMessage(context, msg);
        } else {
          if (mounted) setState(() => _status = msg);
        }
    }
  }

  void _sys(String text) {
    if (!mounted) return;
    setState(
      () => _messages.add({
        'user': '系统',
        'text': text,
        'mine': false,
        'system': true,
      }),
    );
    _scrollBottom();
  }

  void _scrollBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_msgScroll.hasClients) return;
      _msgScroll.animateTo(
        _msgScroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  bool _hasLink(String t) => RegExp(
    r'https?://|www\.|[a-z0-9][a-z0-9\-]{1,62}\.(com|cn|net|org|io|me|tv|cc|vip|xyz|top|info|app|live|site|shop|link|co|uk|jp|kr|ru|de|fr|edu|gov|biz|pro|mobi|asia)(/|\?|#|:|\s|$)',
  ).hasMatch(t.toLowerCase());

  void _sendChat() {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    if (text.length > 500) {
      showGlassMessage(context, '消息不能超过 500 个字符');
      return;
    }
    if (_hasLink(text)) {
      showGlassMessage(context, '聊天消息不允许发送网页链接');
      return;
    }
    setState(
      () => _messages.add({
        'user': Session.instance.user?.displayName ?? '我',
        'text': text,
        'mine': true,
        'system': false,
      }),
    );
    _scrollBottom();
    _send('chat', {'message': text});
    _msgCtrl.clear();
    _replyToName = null;
  }

  Future<void> _showSendDanmakuDialog() async {
    final ctrl = TextEditingController(
      text: _replyToName != null ? '@${_replyToName!} ' : _msgCtrl.text,
    );
    ctrl.selection = TextSelection.fromPosition(
      TextPosition(offset: ctrl.text.length),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text('发送聊天弹幕'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(hintText: '输入聊天内容'),
            onSubmitted: (_) => Navigator.pop(ctx, true),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('发送'),
            ),
          ],
        );
      },
    );
    if (ok == true) {
      _msgCtrl.text = ctrl.text;
      _sendChat();
    }
    ctrl.dispose();
  }

  bool _isValidPlayUrl(String? url) => isValidPlayUrl(url);

  Future<void> _initPlayer() async {
    setState(() {
      _playerLoading = true;
      _playerError = null;
    });
    try {
      // 优先复用房间内已解析直链，避免重复解析
      final suppliedPlayUrl = (widget.playUrl ?? '').trim();
      if (suppliedPlayUrl.isNotEmpty && !_isValidPlayUrl(suppliedPlayUrl)) {
        throw Exception('invalid watch play url');
      }
      String? playUrl = _isValidPlayUrl(suppliedPlayUrl)
          ? suppliedPlayUrl
          : null;
      final headers = <String, String>{
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
      };
      headers.addAll(_roomHeaders);

      if (widget.vodId > 0) {
        final d = await _api.fetchDetail(widget.vodId);
        if (d.playSources.isEmpty) throw Exception('该影片暂无播放源');
        final si = widget.initialSourceIndex.clamp(0, d.playSources.length - 1);
        final source = d.playSources[si];
        if (source.episodes.isEmpty) throw Exception('该线路暂无剧集');
        final ei = widget.initialEpisodeIndex.clamp(
          0,
          source.episodes.length - 1,
        );
        final raw = source.episodes[ei].url.trim().replaceAll(r'\/', '/');
        if (source.referer.isNotEmpty) headers['Referer'] = source.referer;
        if (playUrl == null || playUrl.isEmpty) {
          final cached = await _api.getWatchResolvedPlayCache(
            vodId: widget.vodId,
            sourceIndex: si,
            episodeIndex: ei,
            rawUrl: raw,
          );
          // 缓存的 URL 必须连同请求头一起复用，否则源站会拒绝播放。
          headers.addAll(cached.headers);
          if (cached.isValid) playUrl = cached.url;
        }
        if (playUrl == null || playUrl.isEmpty) {
          final lower = raw.toLowerCase();
          final needsParse =
              source.needsParse ||
              lower.contains('player-code-') ||
              lower.startsWith('section:') ||
              lower.startsWith('cycani_section:');
          playUrl = await resolveWithSniff(
            context,
            api: _api,
            rawUrl: raw,
            customParseUrl: source.needsParse ? source.parseUrl : null,
            needsParse: needsParse,
            from: source.code.isNotEmpty ? source.code : source.show,
          );
          if (_isValidPlayUrl(playUrl)) {
            _api.setWatchResolvedPlayCache(
              vodId: widget.vodId,
              sourceIndex: si,
              episodeIndex: ei,
              rawUrl: raw,
              url: playUrl!,
              headers: headers,
            );
            _roomHeaders.addAll(headers);
          }
        }
      }

      final urlToPlay = (playUrl ?? '').trim();
      if (urlToPlay.isEmpty) throw Exception('该房间未绑定影片，无法播放');
      if (!_isValidPlayUrl(urlToPlay)) throw Exception('invalid play url');
      if (!mounted || _disposed) return;

      final old = _player;
      _player = null;
      old?.removeListener(_onPlayerUpdate);
      await old?.disposeSafely();

      // 进房成员只有 URL 时也要尽力还原请求头；逐一尝试找出源站接受的组合。
      final ua =
          headers['User-Agent'] ??
          'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';
      final variants = <MapEntry<String, Map<String, String>>>[
        MapEntry(urlToPlay, Map<String, String>.from(headers)),
        MapEntry(urlToPlay, {'User-Agent': ua}),
        MapEntry(urlToPlay, const <String, String>{}),
      ];
      if (headers.containsKey('Referer')) {
        final noRef = Map<String, String>.from(headers)..remove('Referer');
        variants.insert(1, MapEntry(urlToPlay, noRef));
      }
      final encoded = urlToPlay.replaceAll(' ', '%20');
      if (encoded != urlToPlay) {
        variants
          ..add(MapEntry(encoded, Map<String, String>.from(headers)))
          ..add(MapEntry(encoded, {'User-Agent': ua}))
          ..add(MapEntry(encoded, const <String, String>{}));
      }

      VlcVideoController? chosen;
      Object? lastError;
      for (final v in variants) {
        final candidate = VlcVideoController();
        try {
          await candidate.open(v.key, headers: v.value);
          await candidate.play();
          // libmpv 的错误可能异步到达，必须确认真的开始播放后再认定该组合可用。
          final startedAt = DateTime.now();
          while (mounted &&
              !_disposed &&
              DateTime.now().difference(startedAt) <
                  const Duration(seconds: 2)) {
            final pv = candidate.value;
            if (pv.hasError) {
              throw Exception(pv.errorDescription ?? '播放器错误');
            }
            if (pv.isPlaying || pv.position.inMilliseconds > 0) break;
            await Future.delayed(const Duration(milliseconds: 120));
          }
          if (candidate.value.hasError) {
            throw Exception(candidate.value.errorDescription ?? '播放器错误');
          }
          chosen = candidate;
          break;
        } catch (e) {
          lastError = e;
          await candidate.disposeSafely();
        }
      }
      if (chosen == null) throw lastError ?? Exception('无法打开播放地址');
      if (!mounted || _disposed) {
        await chosen.disposeSafely();
        return;
      }
      final chosenPlayer = chosen!;
      chosenPlayer.addListener(_onPlayerUpdate);
      setState(() {
        _player = chosenPlayer;
        _playerLoading = false;
        _playerError = null;
        _lastPos = chosenPlayer.value.position;
        _lastPlaying = chosenPlayer.value.isPlaying;
      });
    } catch (e) {
      if (!mounted || _disposed) return;
      setState(() {
        _playerLoading = false;
        _playerError = '播放失败';
      });
    }
  }

  void _onPlayerUpdate() {
    final c = _player;
    if (c == null || !mounted) return;
    final v = c.value;
    if (v.hasError) {
      setState(() {
        _playerError =
            v.errorDescription == null || v.errorDescription!.isEmpty
            ? '播放失败'
            : '播放失败: ${v.errorDescription}';
        _playerLoading = false;
      });
      return;
    }
    if (!v.isInitialized) return;
    if (_applyingRemote ||
        (_remoteUntil != null && DateTime.now().isBefore(_remoteUntil!))) {
      _lastPos = v.position;
      _lastPlaying = v.isPlaying;
      return;
    }
    if (v.isPlaying != _lastPlaying) {
      _lastPlaying = v.isPlaying;
      _lastPos = v.position;
      _send('sync', {
        'action': v.isPlaying ? 'play' : 'pause',
        'time': v.position.inMilliseconds / 1000,
      });
      return;
    }
    final delta = v.position.inMilliseconds - _lastPos.inMilliseconds;
    if (delta.abs() >= 2500)
      _send('sync', {
        'action': 'seek',
        'time': v.position.inMilliseconds / 1000,
      });
    if (delta >= 0 || delta.abs() >= 2500) _lastPos = v.position;
  }

  Future<void> _applyRemote(String action, double seconds) async {
    final c = _player;
    if (c == null || !c.value.isInitialized) return;
    _applyingRemote = true;
    _remoteUntil = DateTime.now().add(const Duration(seconds: 3));
    try {
      final target = Duration(milliseconds: (seconds * 1000).round());
      if ((target - c.value.position).abs().inMilliseconds > 900)
        await c.seekTo(target);
      if (action == 'play') await c.play();
      if (action == 'pause') await c.pause();
    } finally {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      _applyingRemote = false;
      _lastPos = c.value.position;
      _lastPlaying = c.value.isPlaying;
    }
  }

  void _syncNow() {
    final c = _player;
    if (c == null || !c.value.isInitialized) return;
    _send('sync', {
      'action': c.value.isPlaying ? 'play' : 'pause',
      'time': c.value.position.inMilliseconds / 1000,
    });
  }

  void _togglePlay() {
    final c = _player;
    if (c == null || !c.value.isInitialized) return;
    c.value.isPlaying ? c.pause() : c.play();
    _showControlsTemp();
  }

  void _showControlsTemp() {
    _hideControlsTimer?.cancel();
    if (mounted) setState(() => _showControls = true);
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted || !(_player?.value.isPlaying ?? false)) return;
      setState(() => _showControls = false);
    });
  }

  void _toggleFullscreen() {
    setState(() => _fullscreen = !_fullscreen);
    if (_fullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
  }

  String _fmt(int ms) {
    final t = (ms / 1000).floor();
    final h = t ~/ 3600, m = (t % 3600) ~/ 60, s = t % 60;
    return h > 0
        ? '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}'
        : '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final player = _buildPlayer();
    if (_fullscreen) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _toggleFullscreen();
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(child: player),
        ),
      );
    }
    return PopScope(
      canPop: true,
      child: GlassScaffold(
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              height: 230,
              child: ColoredBox(color: Colors.black, child: player),
            ),
            _buildActionBar(),
            Expanded(child: _buildChatList()),
            _buildInput(),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayer() {
    final c = _player;
    final showVideo =
        c != null && c.value.isInitialized && _playerError == null;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Colors.black),
        if (showVideo)
          Center(
            child: AspectRatio(
              aspectRatio: c.value.aspectRatio > 0
                  ? c.value.aspectRatio
                  : (16 / 9),
              child: c.buildView(fit: BoxFit.contain),
            ),
          ),
        if (_playerLoading)
          const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF39C5BB)),
            ),
          ),
        if (_playerError != null && !_playerLoading)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 42),
                  const SizedBox(height: 8),
                  Text(
                    _playerError ?? '播放失败',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton(onPressed: _initPlayer, child: Text('重试')),
                ],
              ),
            ),
          ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => _showControls
                ? setState(() => _showControls = false)
                : _showControlsTemp(),
            onDoubleTap: _togglePlay,
          ),
        ),
        if (showVideo) _buildOverlay(c),
        if (_danmakuOn && _danmakuQueue.isNotEmpty) _buildDanmakuOverlay(),
        if (_fullscreen && showVideo)
          Positioned(
            right: 14,
            bottom: 64,
            child: GestureDetector(
              onTap: _showSendDanmakuDialog,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                ),
                child: const Icon(
                  Icons.chat_bubble_outline_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDanmakuOverlay() {
    final items = _danmakuQueue.length > 6
        ? _danmakuQueue.sublist(_danmakuQueue.length - 6)
        : _danmakuQueue;
    return Positioned(
      left: 12,
      right: 80,
      top: 44,
      child: IgnorePointer(
        ignoring: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final m in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: GestureDetector(
                  onTap: () {
                    final name = asString(m['user'], '匿名');
                    setState(() => _replyToName = name);
                    _msgCtrl.text = '@$name ';
                    _msgCtrl.selection = TextSelection.fromPosition(
                      TextPosition(offset: _msgCtrl.text.length),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${asString(m['user'], '匿名')}: ${asString(m['text'])}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverlay(VlcVideoController c) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_showControls) ...[
          Positioned(top: 0, left: 0, right: 0, child: _topBar()),
          Positioned(left: 0, right: 0, bottom: 0, child: _bottomBar(c)),
        ] else
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ValueListenableBuilder<PlayerValue>(
              valueListenable: c,
              builder: (_, v, _) {
                final p = v.duration.inMilliseconds > 0
                    ? (v.position.inMilliseconds / v.duration.inMilliseconds)
                          .clamp(0.0, 1.0)
                    : 0.0;
                return LinearProgressIndicator(
                  value: p,
                  minHeight: 3,
                  backgroundColor: Colors.black26,
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _topBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
            splashRadius: 22,
            onPressed: () {
              if (_fullscreen) {
                _toggleFullscreen();
              } else {
                Navigator.of(context).pop();
              }
            },
          ),
          Expanded(
            child: Text(
              widget.vodName.isNotEmpty ? widget.vodName : widget.roomName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              _danmakuOn
                  ? Icons.subtitles_rounded
                  : Icons.subtitles_off_rounded,
              color: Colors.white,
            ),
            tooltip: '聊天弹幕',
            splashRadius: 22,
            onPressed: () => setState(() => _danmakuOn = !_danmakuOn),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(VlcVideoController c) {
    return ValueListenableBuilder<PlayerValue>(
      valueListenable: c,
      builder: (context, v, _) {
        final pos = v.position;
        final dur = v.duration;
        final playing = v.isPlaying;
        final prog = dur.inMilliseconds > 0
            ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
            : 0.0;
        return Container(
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
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 28,
                ),
                splashRadius: 22,
                onPressed: _togglePlay,
              ),
              Text(
                _fmt(pos.inMilliseconds),
                style: TextStyle(color: Colors.white, fontSize: 12),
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
                    value: prog,
                    onChanged: dur.inMilliseconds > 0
                        ? (x) => c.seekTo(
                            Duration(
                              milliseconds: (dur.inMilliseconds * x).toInt(),
                            ),
                          )
                        : null,
                    activeColor: const Color(0xFF39C5BB),
                    inactiveColor: Colors.white24,
                  ),
                ),
              ),
              Text(
                _fmt(dur.inMilliseconds),
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
              IconButton(
                icon: Icon(
                  _fullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  color: Colors.white,
                ),
                splashRadius: 22,
                onPressed: _toggleFullscreen,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActionBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panelColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFF4F5F7);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFFE7E9EE);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: panelColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.group_rounded,
                  size: 18,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.62),
                ),
                const SizedBox(width: 6),
                Text(
                  '$_onlineCount/10',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          _actionBtn(
            icon: Icons.movie_filter_rounded,
            label: '换剧',
            onTap: _changeDrama,
          ),
          const SizedBox(width: 10),
          _actionBtn(
            icon: Icons.playlist_play_rounded,
            label: '选集',
            onTap: _showEpisodePicker,
          ),
          const SizedBox(width: 10),
          InkWell(
            onTap: _showRoomSettings,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: panelColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              child: Icon(
                Icons.settings_rounded,
                size: 20,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : const Color(0xFFE3E6EB),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeDrama() async {
    if (!_isHost) {
      showGlassMessage(context, '只有房主可以换剧');
      return;
    }
    final picked = await Navigator.of(context).push<VideoItem>(
      MaterialPageRoute(builder: (_) => const SearchPage(pickMode: true)),
    );
    if (picked == null || !mounted) return;
    _send('change', {
      'vod_id': picked.id,
      'vod_name': picked.name,
      'vod_pic': picked.pic,
      'source_index': 0,
      'episode_index': 0,
      'play_headers': _roomHeaders,
    });
    showGlassMessage(context, '已切换到 ${picked.name}');
  }

  Future<void> _showEpisodePicker() async {
    if (widget.vodId <= 0) {
      showGlassMessage(context, '当前房间未绑定影片');
      return;
    }
    try {
      final d = await _api.fetchDetail(widget.vodId);
      if (!mounted) return;
      if (d.playSources.isEmpty) {
        showGlassMessage(context, '暂无可选剧集');
        return;
      }
      final source =
          d.playSources[widget.initialSourceIndex.clamp(
            0,
            d.playSources.length - 1,
          )];
      await showGlassSheet<void>(
        context,
        builder: (ctx) {
          return SizedBox(
            height: 360,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '选集 · ${d.item.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 2.2,
                        ),
                    itemCount: source.episodes.length,
                    itemBuilder: (_, i) {
                      final ep = source.episodes[i];
                      final active = i == widget.initialEpisodeIndex;
                      return InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          showGlassMessage(context, '当前版本请从视频详情页选择集数后进入房间');
                        },
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: active
                                ? GlassPalette.accent.withValues(alpha: 0.12)
                                : const Color(0xFFF5F6FA),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: active
                                  ? GlassPalette.accent
                                  : const Color(0xFFE5E7EB),
                            ),
                          ),
                          child: Text(
                            ep.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: active
                                  ? GlassPalette.accent
                                  : GlassPalette.ink,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
    } catch (e) {
      if (mounted) showGlassMessage(context, '加载剧集失败：$e');
    }
  }

  void _showRoomSettings() {
    showGlassSheet<void>(
      context,
      builder: (ctx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '房间设置',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.sync_rounded),
              title: Text('同步播放'),
              subtitle: Text(_status),
              onTap: () {
                Navigator.pop(ctx);
                _syncNow();
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout_rounded),
              title: Text('退出房间'),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.of(context).maybePop();
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildChatList() {
    if (_messages.isEmpty) {
      return Center(
        child: Text(
          '暂无消息，和大家一起看吧',
          style: TextStyle(
            fontSize: 12.5,
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.45),
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _msgScroll,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      itemCount: _messages.length,
      itemBuilder: (_, i) {
        final m = _messages[i];
        if (m['system'] == true) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Center(
              child: Text(
                asString(m['text']),
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.45),
                ),
              ),
            ),
          );
        }
        final mine = m['mine'] == true;
        final name = mine ? '我' : asString(m['user'], '影迷');
        final avatar = mine
            ? (Session.instance.user?.avatar ?? '')
            : asString(m['avatar']);
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final bubble = GestureDetector(
          onTap: () {
            if (mine) return;
            setState(() => _replyToName = name);
            _msgCtrl.text = '@$name ';
            _msgCtrl.selection = TextSelection.fromPosition(
              TextPosition(offset: _msgCtrl.text.length),
            );
          },
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.62,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: mine
                    ? (isDark
                          ? const Color(0xFF1F4A46)
                          : const Color(0xFFEAF8F6))
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.white),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: mine
                      ? (isDark
                            ? const Color(0xFF2E6A64)
                            : const Color(0xFFBFEAE5))
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : const Color(0xFFECEFF3)),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                asString(m['text']),
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
        );

        if (mine) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.45),
                        ),
                      ),
                      const SizedBox(height: 4),
                      bubble,
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _avatar(name: name, url: avatar, badge: false),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _avatar(name: name, url: avatar, badge: true),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.45),
                      ),
                    ),
                    const SizedBox(height: 4),
                    bubble,
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _avatar({
    required String name,
    required String url,
    required bool badge,
  }) {
    final initial = name.isNotEmpty ? name.substring(0, 1) : '影';
    return SizedBox(
      width: 42,
      height: 42,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            radius: 21,
            backgroundColor: Theme.of(context).brightness == Brightness.dark
                ? Colors.white.withValues(alpha: 0.12)
                : const Color(0xFFEDEFF3),
            backgroundImage: url.isNotEmpty ? NetworkImage(url) : null,
            child: url.isEmpty
                ? Text(
                    initial,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.62),
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : null,
          ),
          if (badge)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFC54D),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF1E1E1E)
                        : Colors.white,
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.star_rounded,
                  size: 10,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInput() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyToName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '回复 @$_replyToName',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.62),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() {
                        _replyToName = null;
                        _msgCtrl.clear();
                      }),
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: GlassTextField(
                    controller: _msgCtrl,
                    hintText: _replyToName != null
                        ? '回复 @$_replyToName…'
                        : '说点什么…',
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
          ],
        ),
      ),
    );
  }
}

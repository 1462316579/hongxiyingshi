import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:idsfun/mobile/core/app_log.dart';
import 'package:flutter/services.dart';

import '../../core/api/mobile_api.dart';
import '../../core/models/json_utils.dart';
import '../../core/models/video.dart';
import '../../core/session.dart';
import 'models/vlc_video_controller.dart';
import '../../theme/glass_theme.dart';
import '../../utils/sniff_webview.dart';
import '../../widgets/liquid_glass.dart';

class WatchRoomPage extends StatefulWidget {
  const WatchRoomPage({
    super.key,
    required this.roomId,
    required this.roomName,
    this.vodId,
    this.vodName = '',
    this.wsUrl,
    this.tcpHost = '',
    this.tcpPort = 0,
    this.password = '',
    this.playUrl,
    this.headers,
    this.playHeaders,
    this.initialSourceIndex = 0,
    this.initialEpisodeIndex = 0,
  });

  final int roomId;
  final String roomName;
  final int? vodId;
  final String vodName;
  final String? wsUrl;
  final String tcpHost;
  final int tcpPort;
  final String password;
  final String? playUrl;
  final Map<String, String>? headers;
  /// 房间记录里的复用请求头，进房成员据此还原 Referer/Cookie 等。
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
  bool _playerInitInFlight = false;
  String? _playerError;
  bool _showControls = true;
  bool _fullscreen = false;
  bool _applyingRemote = false;
  DateTime? _remoteUntil;
  Duration _lastPos = Duration.zero;
  bool _lastPlaying = false;
  bool _isHost = false;
  bool _danmakuOn = true;
  final List<Map<String, dynamic>> _danmakuQueue = [];
  final TextEditingController _fullscreenChatCtrl = TextEditingController();
  late int _vodId = widget.vodId ?? 0;
  late String _vodName = widget.vodName;
  late int _episodeIndex = widget.initialEpisodeIndex;
  late int _sourceIndex = widget.initialSourceIndex;
  Map<String, String> _roomHeaders = <String, String>{};

  @override
  void initState() {
    super.initState();
    _roomHeaders = Map<String, String>.from(
      widget.playHeaders ?? widget.headers ?? const <String, String>{},
    );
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
    _fullscreenChatCtrl.dispose();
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
    // 非房主不发送播放同步/换剧指令，仅房主进度为准
    if (!_isHost && (type == 'sync' || type == 'change')) return;
    try {
      s.add(jsonEncode({'type': type, ...payload}));
    } catch (_) {}
  }

  /// 后端 change 消息里的请求头可能是 map，也可能是 JSON 字符串。
  Map<String, String> _parseRoomHeaders(dynamic value) {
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
        if (mine) break; // 本地已展示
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
      case 'change':
        final name = asString(data['vod_name']);
        final playUrl = asString(data['play_url']);
        final vid = asInt(data['vod_id']);
        final ei = asInt(data['episode_index']);
        final incomingHeaders = _parseRoomHeaders(data['play_headers']);
        if (incomingHeaders.isNotEmpty) _roomHeaders = incomingHeaders;
        _sys(
          '${asString(data['user_name'], '成员')} 切换了影片${name.isNotEmpty ? '：$name' : ''}',
        );
        if (vid > 0) {
          setState(() {
            _vodId = vid;
            _vodName = name.isNotEmpty ? name : _vodName;
            _episodeIndex = ei;
            _playerError = null;
          });
          _initPlayerFor(
            vodId: vid,
            vodName: name,
            playUrl: playUrl,
            episodeIndex: ei,
            sourceIndex: 0,
          );
        }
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
  }

  void _sendFullscreenChat() {
    final text = _fullscreenChatCtrl.text.trim();
    if (text.isEmpty) return;
    if (text.length > 500) {
      showGlassMessage(context, '消息不能超过 500 个字符');
      return;
    }
    if (_hasLink(text)) {
      showGlassMessage(context, '聊天消息不允许发送网页链接');
      return;
    }
    final msg = {
      'user': Session.instance.user?.displayName ?? '我',
      'text': text,
      'mine': true,
      'system': false,
    };
    setState(() {
      _messages.add(msg);
      // 本地发送也上弹幕，方便反馈
      _danmakuQueue.add(msg);
      if (_danmakuQueue.length > 30)
        _danmakuQueue.removeRange(0, _danmakuQueue.length - 30);
    });
    _scrollBottom();
    _send('chat', {'message': text});
    _fullscreenChatCtrl.clear();
  }

  Future<void> _initPlayerFor({
    required int vodId,
    String vodName = '',
    String? playUrl,
    int episodeIndex = 0,
    int sourceIndex = 0,
  }) async {
    _vodId = vodId;
    if (vodName.isNotEmpty) _vodName = vodName;
    _episodeIndex = episodeIndex;
    _sourceIndex = sourceIndex;
    await _initPlayer(directPlayUrl: playUrl);
  }

  Future<void> _initPlayer({String? directPlayUrl}) async {
    // 服务端 change、本地切剧、重试等可能在同一时刻触发多次初始化。
    // 播放器初始化不可重入：重复调用会互相 dispose/rethrow，并把 async
    // 调用链越堆越深，低端机会表现为闪退/ANR。
    if (_playerInitInFlight) return;
    _playerInitInFlight = true;
    try {
      await _initPlayerInternal(directPlayUrl: directPlayUrl);
    } finally {
      _playerInitInFlight = false;
    }
  }

  Future<void> _initPlayerInternal({String? directPlayUrl}) async {
    setState(() {
      _playerLoading = true;
      _playerError = null;
    });
    try {
      final suppliedPlayUrl = (directPlayUrl ?? widget.playUrl ?? '').trim();
      String? playUrl =
          suppliedPlayUrl.isNotEmpty &&
              (suppliedPlayUrl.startsWith('http://') ||
                  suppliedPlayUrl.startsWith('https://'))
          ? suppliedPlayUrl
          : null;
      final headers = <String, String>{
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
      };
      if (widget.headers != null) headers.addAll(widget.headers!);
      headers.addAll(_roomHeaders);

      Future<String?> resolveFromSource() async {
        if (_vodId <= 0) return null;
        final d = await _api.fetchDetail(_vodId);
        if (d.playSources.isEmpty) return null;
        final si = _sourceIndex.clamp(0, d.playSources.length - 1);
        final source = d.playSources[si];
        if (source.episodes.isEmpty) return null;
        final ei = _episodeIndex.clamp(0, source.episodes.length - 1);
        final raw = source.episodes[ei].url.trim().replaceAll(r'\/', '/');
        if (source.referer.isNotEmpty && !headers.containsKey('Referer')) {
          headers['Referer'] = source.referer;
        }
        final cached = await _api.getWatchResolvedPlayCache(
          vodId: _vodId,
          sourceIndex: si,
          episodeIndex: ei,
          rawUrl: raw,
        );
        appLog(
          '[WatchRoom] resolve cache hit=${cached.isValid} headers=${cached.headers.keys.toList()}',
        );
        // 缓存里的请求头与 URL 同等重要，缺了它源站会直接拒绝播放。
        headers.addAll(cached.headers);
        String? resolved = cached.isValid ? cached.url : null;
        bool looksLikeUrl(String? v) {
          final s = (v ?? '').trim();
          return s.startsWith('http://') || s.startsWith('https://');
        }

        if (!looksLikeUrl(resolved)) {
          final lower = raw.toLowerCase();
          final needsParse =
              source.needsParse ||
              lower.contains('player-code-') ||
              lower.startsWith('section:') ||
              lower.startsWith('cycani_section:');
          final detailed = await _api.resolvePlayDetailed(
            raw,
            customParseUrl: source.needsParse ? source.parseUrl : null,
            needsParse: needsParse,
          );
          headers.addAll(detailed.headers);
          if (detailed.url.isNotEmpty && !detailed.sniff) {
            resolved = detailed.url;
          } else {
            resolved = await _api.resolvePlayUrl(
              raw,
              customParseUrl: source.needsParse ? source.parseUrl : null,
              needsParse: needsParse,
            );
          }
          if (looksLikeUrl(resolved) && isValidPlayUrl(resolved)) {
            _api.setWatchResolvedPlayCache(
              vodId: _vodId,
              sourceIndex: si,
              episodeIndex: ei,
              rawUrl: raw,
              url: resolved!.trim(),
              headers: headers,
            );
          }
        }
        final result = looksLikeUrl(resolved) ? resolved!.trim() : null;
        if (result != null) _roomHeaders = Map<String, String>.from(headers);
        return result;
      }

      // 有直链时先补齐 Referer（失败不阻断）
      if (_vodId > 0) {
        try {
          final d = await _api.fetchDetail(_vodId);
          if (d.playSources.isNotEmpty) {
            final si = _sourceIndex.clamp(0, d.playSources.length - 1);
            final source = d.playSources[si];
            if (source.referer.isNotEmpty && !headers.containsKey('Referer')) {
              headers['Referer'] = source.referer;
            }
          }
        } catch (_) {}
      }

      if (playUrl == null || !isValidPlayUrl((playUrl ?? '').trim())) {
        // 房间/缓存里的直链无效（如 HTML 页），回退重新解析源地址。
        final fallback = await resolveFromSource();
        if (fallback != null && isValidPlayUrl(fallback)) {
          playUrl = fallback;
        }
      }

      final urlToPlay = (playUrl ?? '').trim();
      if (urlToPlay.isEmpty) throw Exception('该房间未绑定影片，无法播放');
      if (!isValidPlayUrl(urlToPlay)) {
        throw Exception('invalid play url: $urlToPlay');
      }
      if (!mounted || _disposed) return;
      appLog(
        '[WatchRoom] play url=$urlToPlay headers=${headers.keys.toList()}',
      );

      Future<VlcVideoController> openWithVariants(String url) async {
        if (!isValidPlayUrl(url)) {
          throw Exception('invalid play url: $url');
        }
        final base = Map<String, String>.from(headers);
        final ua =
            base['User-Agent'] ??
            'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';
        final variants = <MapEntry<String, Map<String, String>>>[];
        void add(String u, Map<String, String> h) {
          final key = '$u\x00${h.keys.join(",")}\x00${h.values.join(",")}';
          if (variants.any(
            (v) =>
                '${v.key}\x00${v.value.keys.join(",")}\x00${v.value.values.join(",")}' ==
                key,
          ))
            return;
          variants.add(MapEntry(u, Map<String, String>.from(h)));
        }

        add(url, base);
        // 去掉 Referer（部分源站会拒绝带 Referer 的请求）
        if (base.containsKey('Referer')) {
          final noRef = Map<String, String>.from(base)..remove('Referer');
          add(url, noRef);
        }
        // 仅 UA / 完全无请求头（部分源站会拒绝任何自定义头）
        add(url, {'User-Agent': ua});
        add(url, const <String, String>{});
        // URL 编码变体
        final encodedUrl = url.replaceAll(' ', '%20');
        if (encodedUrl != url) add(encodedUrl, base);
        final uri = Uri.tryParse(url);
        if (uri != null) {
          final encoded = uri
              .replace(
                pathSegments: uri.pathSegments,
                queryParameters: uri.queryParameters.isEmpty
                    ? null
                    : uri.queryParameters,
              )
              .toString();
          if (encoded != url) {
            add(encoded, base);
            if (base.containsKey('Referer')) {
              final noRef = Map<String, String>.from(base)..remove('Referer');
              add(encoded, noRef);
            }
            add(encoded, {'User-Agent': ua});
            add(encoded, const <String, String>{});
          }
        }

        Object? lastErr;
        for (final v in variants) {
          final old = _player;
          _player = null;
          old?.removeListener(_onPlayerUpdate);
          await old?.disposeSafely();
          final c = VlcVideoController();
          try {
            await c.open(v.key, headers: v.value);
            return c;
          } catch (e) {
            lastErr = e;
            appLog(
              '[WatchRoom] variant failed url=${v.key} headers=${v.value.keys.toList()}: $e',
            );
            await c.disposeSafely();
          }
        }
        throw lastErr ?? Exception('无法打开播放地址');
      }

      VlcVideoController c;
      try {
        c = await openWithVariants(urlToPlay);
      } catch (e) {
        appLog('[WatchRoom] direct play failed: $e');
        // 先短暂等待后重试（详情页刚暂停播放器，可能存在资源释放时序）
        await Future.delayed(const Duration(milliseconds: 500));
        try {
          c = await openWithVariants(urlToPlay);
        } catch (e2) {
          appLog('[WatchRoom] direct retry failed: $e2');
          // 直链可能过期/请求头不匹配，回退重新解析
          final fallback = await resolveFromSource();
          final retryUrl = (fallback != null && fallback.trim().isNotEmpty)
              ? fallback.trim()
              : urlToPlay;
          try {
            c = await openWithVariants(retryUrl);
          } catch (e3) {
            appLog('[WatchRoom] resolved retry failed: $e3');
            // 最后兜底：强制清空 Referer/自定义头仅 UA，再试一次解析地址
            headers
              ..clear()
              ..addAll({
                'User-Agent':
                    'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
              });
            c = await openWithVariants(retryUrl);
          }
        }
      }
      if (!mounted || _disposed) {
        await c.disposeSafely();
        return;
      }
      c.addListener(_onPlayerUpdate);
      setState(() {
        _player = c;
        _playerLoading = false;
        _playerError = null;
        _lastPos = c.value.position;
        _lastPlaying = c.value.isPlaying;
      });
      await c.play();
      // 等待短暂时间确认真正开始播放；若播放器异步报错则抛出给兜底逻辑。
      final startedAt = DateTime.now();
      while (mounted && !_disposed && DateTime.now().difference(startedAt) < const Duration(seconds: 3)) {
        final v = c.value;
        if (v.hasError) {
          throw Exception(v.errorDescription ?? '播放器错误');
        }
        if (v.isPlaying || v.position.inMilliseconds > 0) break;
        await Future.delayed(const Duration(milliseconds: 120));
      }
      final v = c.value;
      if (v.hasError) {
        throw Exception(v.errorDescription ?? '播放器错误');
      }
    } catch (e) {
      appLog('[WatchRoom] play failed: $e');
      final failedPlayer = _player;
      _player = null;
      _lastPlaying = false;
      failedPlayer?.removeListener(_onPlayerUpdate);
      await failedPlayer?.disposeSafely();
      if (!mounted || _disposed) return;
      final msg = e.toString().trim();
      setState(() {
        _playerLoading = false;
        _playerError = msg.isEmpty ? '播放失败' : '播放失败: $msg';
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
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: _initPlayer,
                    child: const Text('重试'),
                  ),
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
        if (_fullscreen && _danmakuOn && _danmakuQueue.isNotEmpty)
          _buildDanmakuOverlay(),
        if (showVideo) _buildOverlay(c),
      ],
    );
  }

  Widget _buildDanmakuOverlay() {
    final items = _danmakuQueue.length > 6
        ? _danmakuQueue.sublist(_danmakuQueue.length - 6)
        : _danmakuQueue;
    return Positioned(
      left: 12,
      right: 90,
      top: 48,
      child: IgnorePointer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${asString(items[i]['user'], '影迷')}：${asString(items[i]['text'])}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      height: 1.2,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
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
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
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
                        value: prog,
                        onChanged: dur.inMilliseconds > 0
                            ? (x) => c.seekTo(
                                Duration(
                                  milliseconds: (dur.inMilliseconds * x)
                                      .toInt(),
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
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  if (_fullscreen)
                    IconButton(
                      icon: Icon(
                        _danmakuOn
                            ? Icons.subtitles_rounded
                            : Icons.subtitles_off_rounded,
                        color: _danmakuOn
                            ? const Color(0xFF39C5BB)
                            : Colors.white70,
                      ),
                      splashRadius: 22,
                      tooltip: '聊天弹幕',
                      onPressed: () => setState(() => _danmakuOn = !_danmakuOn),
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
              if (_fullscreen && _danmakuOn)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: TextField(
                            controller: _fullscreenChatCtrl,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                            decoration: InputDecoration(
                              hintText: '发条聊天弹幕…',
                              hintStyle: const TextStyle(
                                color: Colors.white54,
                                fontSize: 13,
                              ),
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.16),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 0,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(18),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onSubmitted: (_) => _sendFullscreenChat(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _sendFullscreenChat,
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFF39C5BB),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Text(
                            '发送',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActionBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFFF4F5F7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE7E9EE)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.group_rounded,
                  size: 18,
                  color: GlassPalette.inkSoft,
                ),
                const SizedBox(width: 6),
                Text(
                  '$_onlineCount/10',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: GlassPalette.ink,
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
                color: const Color(0xFFF4F5F7),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE7E9EE)),
              ),
              child: const Icon(
                Icons.settings_rounded,
                size: 20,
                color: GlassPalette.ink,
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE3E6EB)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: GlassPalette.ink),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: GlassPalette.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeDrama() async {
    final ctrl = TextEditingController();
    List<dynamic> results = [];
    bool loading = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setS) {
            Future<void> doSearch() async {
              final kw = ctrl.text.trim();
              if (kw.isEmpty) return;
              setS(() => loading = true);
              try {
                final r = await _api.search(kw, page: 1, limit: 20);
                results = r.items
                    .map(
                      (e) => {
                        'vod_id': e.id,
                        'vod_name': e.name,
                        'vod_pic': e.pic,
                        'vod_remarks': e.remarks,
                      },
                    )
                    .toList();
              } catch (_) {
                results = [];
              }
              if (ctx.mounted) setS(() => loading = false);
            }

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.62,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '换剧',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: GlassPalette.ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: ctrl,
                            decoration: InputDecoration(
                              hintText: '搜索影片名称',
                              filled: true,
                              fillColor: const Color(0xFFF5F6F8),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                            onSubmitted: (_) => doSearch(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: doSearch,
                          child: const Text('搜索'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (loading) const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                      child: results.isEmpty
                          ? Center(
                              child: Text(
                                loading ? '搜索中…' : '输入关键词搜索影片',
                                style: const TextStyle(color: Colors.grey),
                              ),
                            )
                          : ListView.separated(
                              itemCount: results.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final it = asMap(results[i]);
                                final name = asString(it['vod_name']);
                                final remark = asString(it['vod_remarks']);
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: remark.isEmpty
                                      ? null
                                      : Text(
                                          remark,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                  trailing: const Icon(
                                    Icons.play_circle_outline_rounded,
                                  ),
                                  onTap: () async {
                                    Navigator.of(ctx).pop();
                                    await _selectDrama(
                                      asInt(it['vod_id']),
                                      name,
                                    );
                                  },
                                );
                              },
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
  }

  Future<void> _selectDrama(int vodId, String vodName) async {
    if (vodId <= 0) return;
    try {
      final d = await _api.fetchDetail(vodId);
      if (d.playSources.isEmpty) throw Exception('该影片暂无播放源');
      final source = d.playSources[0];
      if (source.episodes.isEmpty) throw Exception('该线路暂无剧集');
      final raw = source.episodes[0].url.trim().replaceAll(r'\/', '/');
      final headers = <String, String>{
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
      };
      if (source.referer.isNotEmpty) headers['Referer'] = source.referer;
      final lower = raw.toLowerCase();
      final needsParse =
          source.needsParse ||
          lower.contains('player-code-') ||
          lower.startsWith('section:') ||
          lower.startsWith('cycani_section:');
      final cached = await _api.getWatchResolvedPlayCache(
        vodId: vodId,
        sourceIndex: 0,
        episodeIndex: 0,
        rawUrl: raw,
      );
      headers.addAll(cached.headers);
      String? playUrl = cached.isValid ? cached.url : null;
      playUrl ??= await _api.resolvePlayUrl(
        raw,
        customParseUrl: source.needsParse ? source.parseUrl : null,
        needsParse: needsParse,
      );
      if (playUrl != null &&
          playUrl.isNotEmpty &&
          isValidPlayUrl(playUrl)) {
        _api.setWatchResolvedPlayCache(
          vodId: vodId,
          sourceIndex: 0,
          episodeIndex: 0,
          rawUrl: raw,
          url: playUrl,
          headers: headers,
        );
        _roomHeaders = Map<String, String>.from(headers);
      }
      _send('change', {
        'vod_id': vodId,
        'vod_name': vodName.isNotEmpty ? vodName : d.item.name,
        'play_url': playUrl ?? '',
        'play_headers': _roomHeaders,
        'episode_index': 0,
      });
      if (mounted) {
        setState(() {
          _vodId = vodId;
          _vodName = vodName.isNotEmpty ? vodName : d.item.name;
          _episodeIndex = 0;
          _sourceIndex = 0;
        });
      }
      await _initPlayerFor(
        vodId: vodId,
        vodName: vodName.isNotEmpty ? vodName : d.item.name,
        playUrl: playUrl,
        episodeIndex: 0,
        sourceIndex: 0,
      );
      _send('sync', {'action': 'pause', 'time': 0});
    } catch (e) {
      if (mounted) showGlassMessage(context, '换剧失败: $e');
    }
  }

  Future<void> _showEpisodePicker() async {
    if ((widget.vodId ?? 0) <= 0) {
      showGlassMessage(context, '当前房间未绑定影片');
      return;
    }
    try {
      final d = await _api.fetchDetail(widget.vodId!);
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
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: GlassPalette.ink,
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
            const Text(
              '房间设置',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: GlassPalette.ink,
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.sync_rounded),
              title: const Text('同步播放'),
              subtitle: Text(_status),
              onTap: () {
                Navigator.pop(ctx);
                _syncNow();
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout_rounded),
              title: const Text('退出房间'),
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
      return const Center(
        child: Text(
          '暂无消息，和大家一起看吧',
          style: TextStyle(fontSize: 12.5, color: GlassPalette.inkFaint),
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
                style: const TextStyle(
                  fontSize: 11,
                  color: GlassPalette.inkFaint,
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
        final bubble = ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.62,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: mine ? const Color(0xFFEAF8F6) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: mine ? const Color(0xFFBFEAE5) : const Color(0xFFECEFF3),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              asString(m['text']),
              style: const TextStyle(
                fontSize: 14,
                height: 1.45,
                color: GlassPalette.ink,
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
                        style: const TextStyle(
                          fontSize: 11,
                          color: GlassPalette.inkFaint,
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
                      style: const TextStyle(
                        fontSize: 11,
                        color: GlassPalette.inkFaint,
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
            backgroundColor: const Color(0xFFEDEFF3),
            backgroundImage: url.isNotEmpty ? NetworkImage(url) : null,
            child: url.isEmpty
                ? Text(
                    initial,
                    style: const TextStyle(
                      color: GlassPalette.inkSoft,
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
                  border: Border.all(color: Colors.white, width: 1.5),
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
        child: Row(
          children: [
            Expanded(
              child: GlassTextField(
                controller: _msgCtrl,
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
    );
  }
}

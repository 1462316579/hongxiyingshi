import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:idsfun/mobile/core/api/mobile_api.dart';
import 'package:idsfun/mobile/core/app_log.dart';
import 'package:idsfun/mobile/core/navigation.dart';
import 'package:idsfun/mobile/pages/login_page.dart';
import 'package:idsfun/mobile/reference/models/user_model.dart';
import 'package:idsfun/mobile/reference/services/api/ssl_management.dart';
import 'package:idsfun/mobile/reference/services/download_manager.dart';
import 'package:idsfun/mobile/reference/widgets/glass_style.dart';
import 'package:idsfun/mobile/theme/glass_theme.dart';
import 'package:idsfun/mobile/utils/sniff_webview.dart';

import '../../widgets/app_loading_gif.dart';

class VideoDetailPage extends StatefulWidget {
  final int vodId;
  final int? initialEpisodeIndex;
  final String? initialPlayFrom;
  final int? initialPositionSeconds;
  final int mid;

  const VideoDetailPage({
    super.key,
    required this.vodId,
    this.initialEpisodeIndex,
    this.initialPlayFrom,
    this.initialPositionSeconds,
    this.mid = 1,
  });

  @override
  State<VideoDetailPage> createState() => _VideoDetailPageState();
}

class _VideoDetailPageState extends State<VideoDetailPage> {
  final _api = OvoApiManager();
  final _mobileApi = MobileApi.instance;
  final ScrollController _episodeScrollController = ScrollController();

  Map<String, dynamic>? _videoDetail;
  bool _isLoading = true;
  String? _errorMessage;

  VideoPlayerController? _controller;
  bool _playerLoading = false;
  bool _isPlaying = false;
  bool _isFullScreen = false;
  String _currentPlayUrl = '';
  String? _currentRawUrl;

  List<String> _playFromList = [];
  List<List<Map<String, String>>> _playUrlsList = [];
  final Map<String, dynamic> _playerMap = {};
  int _currentPlayFromIndex = 0;
  int _currentEpisodeIndex = 0;

  bool _isFavorited = false;
  bool _isLiked = false;

  Timer? _historyTimer;
  bool _autoStarted = false;

  @override
  void initState() {
    super.initState();
    _fetchDetail();
  }

  @override
  void dispose() {
    _historyTimer?.cancel();
    _saveWatchHistory();
    _controller?.dispose();
    _episodeScrollController.dispose();
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _fetchDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final detail = await _mobileApi.fetchDetail(widget.vodId);
      if (!mounted) return;
      setState(() {
        _videoDetail = detail.raw;
        _isLoading = false;
      });
      _parsePlaySources();
      _parsePlayerList();
      _restoreInitialSelection();
      _loadActionStatus();
      // 自动播放（延后，避免进页卡顿）
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (!mounted || _autoStarted || _controller != null || _playerLoading) return;
        _startPlayback();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

  void _restoreInitialSelection() {
    int playFromIndex = 0;
    int episodeIndex = 0;
    if (widget.initialPlayFrom != null && _playFromList.isNotEmpty) {
      final idx = _playFromList.indexOf(widget.initialPlayFrom!);
      if (idx >= 0) playFromIndex = idx;
    }
    if (widget.initialEpisodeIndex != null) {
      episodeIndex = widget.initialEpisodeIndex!;
    }
    if (playFromIndex < 0 || playFromIndex >= _playUrlsList.length)
      playFromIndex = 0;
    final episodes = _playUrlsList.isEmpty
        ? <Map<String, String>>[]
        : _playUrlsList[playFromIndex];
    if (episodeIndex < 0 || episodeIndex >= episodes.length) episodeIndex = 0;
    setState(() {
      _currentPlayFromIndex = playFromIndex;
      _currentEpisodeIndex = episodeIndex;
    });
  }

  Future<void> _loadActionStatus() async {
    final vodId = widget.vodId;
    try {
      final fav = await _api.isVideoFavorited(vodId);
      if (mounted) setState(() => _isFavorited = fav);
    } catch (_) {}
    try {
      final liked = await _mobileApi.isLiked(vodId, mid: widget.mid);
      if (mounted) setState(() => _isLiked = liked);
    } catch (_) {}
  }

  void _parsePlaySources() {
    final detail = _videoDetail;
    if (detail == null) return;
    final playFrom = (detail['vod_play_from'] ?? '').toString();
    final playUrl = (detail['vod_play_url'] ?? '').toString();
    _playFromList = playFrom.isEmpty ? [] : playFrom.split(r'$$$');
    _playUrlsList = [];
    if (playUrl.isNotEmpty) {
      for (final sourceUrl in playUrl.split(r'$$$')) {
        final episodes = <Map<String, String>>[];
        for (final item in sourceUrl.split('#')) {
          final parts = item.split(r'$');
          if (parts.length == 2) {
            episodes.add({
              'name': parts[0],
              'url': parts[1].replaceAll(r'\/', '/'),
            });
          }
        }
        _playUrlsList.add(episodes);
      }
    }
  }

  void _parsePlayerList() {
    final playerList = _videoDetail?['player_list'];
    if (playerList is List) {
      for (final item in playerList) {
        if (item is Map && item['player'] != null) {
          _playerMap[item['player'].toString()] = item;
        }
      }
    }
  }

  String get _currentEpisodeName {
    if (_playUrlsList.isEmpty) return '';
    final episodes =
        _playUrlsList[_currentPlayFromIndex.clamp(0, _playUrlsList.length - 1)];
    if (episodes.isEmpty ||
        _currentEpisodeIndex < 0 ||
        _currentEpisodeIndex >= episodes.length)
      return '';
    return episodes[_currentEpisodeIndex]['name'] ?? '';
  }

  String get _currentRawPlayUrl {
    if (_playUrlsList.isEmpty) return '';
    final episodes =
        _playUrlsList[_currentPlayFromIndex.clamp(0, _playUrlsList.length - 1)];
    if (episodes.isEmpty ||
        _currentEpisodeIndex < 0 ||
        _currentEpisodeIndex >= episodes.length)
      return '';
    return (episodes[_currentEpisodeIndex]['url'] ?? '').trim();
  }

  Future<void> _startPlayback({int? sourceIndex, int? episodeIndex}) async {
    if (_playerLoading) return;
    if (_playUrlsList.isEmpty) {
      _parsePlaySources();
      _parsePlayerList();
    }
    if (_playUrlsList.isEmpty) return;
    final si = (sourceIndex ?? _currentPlayFromIndex).clamp(
      0,
      _playUrlsList.length - 1,
    );
    final episodes = _playUrlsList[si];
    if (episodes.isEmpty) return;
    final ei = (episodeIndex ?? _currentEpisodeIndex).clamp(
      0,
      episodes.length - 1,
    );
    final rawUrl = (episodes[ei]['url'] ?? '').trim();
    if (rawUrl.isEmpty) return;

    setState(() {
      _playerLoading = true;
      _errorMessage = null;
      _currentPlayFromIndex = si;
      _currentEpisodeIndex = ei;
    });

    try {
      final from = _playFromList.length > si ? _playFromList[si] : '';
      final playerInfo = _playerMap[from] is Map
          ? _playerMap[from] as Map
          : const {};
      final parseApi = (playerInfo['url'] ?? '').toString();
      final needsParse =
          playerInfo['type']?.toString() == 'json' && parseApi.isNotEmpty;
      String playUrl = rawUrl;
      if (needsParse) {
        try {
          final sniffed = await resolveWithSniff(
            context,
            api: _mobileApi,
            rawUrl: rawUrl,
            customParseUrl: parseApi.isNotEmpty ? parseApi : null,
            needsParse: needsParse,
            from: from,
          );
          if (sniffed != null && sniffed.trim().isNotEmpty) {
            playUrl = sniffed.trim();
          } else {
            final parsed = await _mobileApi.resolvePlayDetailed(
              rawUrl,
              from: from,
              mid: widget.mid,
              customParseUrl: parseApi,
              needsParse: true,
            );
            final u = parsed.url.trim();
            if (u.isNotEmpty) playUrl = u;
          }
        } catch (_) {
          final parsed = await _mobileApi.resolvePlayDetailed(
            rawUrl,
            from: from,
            mid: widget.mid,
            customParseUrl: parseApi,
            needsParse: true,
          );
          final u = parsed.url.trim();
          if (u.isNotEmpty) playUrl = u;
        }
      }

      final uri = Uri.tryParse(playUrl);
      if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
        throw Exception('播放地址无效');
      }

      final old = _controller;
      _controller = null;
      await old?.dispose();
      final c = VideoPlayerController.networkUrl(
        uri,
        httpHeaders: const {
          'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/124.0 Mobile Safari/537.36',
        },
      );
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      c.addListener(_onPlayerChanged);
      setState(() {
        _controller = c;
        _currentPlayUrl = playUrl;
        _currentRawUrl = rawUrl;
        _playerLoading = false;
      });
      await WakelockPlus.enable();
      if (widget.initialPositionSeconds != null &&
          widget.initialPositionSeconds! > 0 &&
          sourceIndex == null &&
          episodeIndex == null) {
        await c.seekTo(Duration(seconds: widget.initialPositionSeconds!));
      }
      await c.play();
      _autoStarted = true;
      _startHistoryTimer();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _playerLoading = false;
        _errorMessage = '播放失败：$e';
      });
    }
  }

  void _onPlayerChanged() {
    if (!mounted) return;
    final c = _controller;
    if (c == null) return;
    final playing = c.value.isPlaying;
    if (playing != _isPlaying) {
      setState(() => _isPlaying = playing);
    }
    if (c.value.hasError) {
      setState(() => _errorMessage = c.value.errorDescription ?? '播放出错');
    }
  }

  void _startHistoryTimer() {
    _historyTimer?.cancel();
    _historyTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _saveWatchHistory(),
    );
  }

  void _saveWatchHistory() {
    final detail = _videoDetail;
    final c = _controller;
    if (detail == null) return;
    final pos =
        c?.value.position.inSeconds ?? (widget.initialPositionSeconds ?? 0);
    final title = (detail['vod_name'] ?? '').toString();
    final cover = (detail['vod_pic'] ?? '').toString();
    final playFrom = _playFromList.isEmpty
        ? ''
        : _playFromList[_currentPlayFromIndex.clamp(
            0,
            _playFromList.length - 1,
          )];
    unawaited(
      UserStore().addWatchHistory(
        WatchHistoryItem(
          mid: widget.mid,
          videoId: widget.vodId.toString(),
          episodeIndex: _currentEpisodeIndex,
          positionSeconds: pos,
          playFrom: playFrom,
          timestamp: DateTime.now(),
          videoTitle: title,
          videoCover: cover,
        ),
      ),
    );
  }

  Future<void> _toggleFavorite() async {
    try {
      if (_isFavorited) {
        await _api.removeVideoFavorite(widget.vodId);
      } else {
        await _api.addVideoFavorite(widget.vodId);
      }
      if (mounted) setState(() => _isFavorited = !_isFavorited);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('操作失败：$e')));
    }
  }

  Future<void> _toggleLike() async {
    final next = !_isLiked;
    setState(() => _isLiked = next);
    try {
      await _mobileApi.toggleLike(
        vodId: widget.vodId,
        like: next,
        mid: widget.mid,
      );
    } catch (_) {
      if (mounted) setState(() => _isLiked = !next);
    }
  }

  Future<void> _openComments() async {
    try {
      final comments = await _mobileApi.fetchComments(
        widget.vodId,
        mid: widget.mid,
      );
      if (!mounted) return;
      final controller = TextEditingController();
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF1A1830),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        builder: (ctx) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.viewInsetsOf(ctx).bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '评论 ${comments.total}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 280,
                child: comments.items.isEmpty
                    ? const Center(
                        child: Text(
                          '暂无评论',
                          style: TextStyle(color: Colors.white70),
                        ),
                      )
                    : ListView.builder(
                        itemCount: comments.items.length,
                        itemBuilder: (_, i) {
                          final c = comments.items[i];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: (c.avatar ?? '').isNotEmpty
                                ? CircleAvatar(
                                    backgroundImage: NetworkImage(
                                      _mobileApi.imageUrl(c.avatar),
                                    ),
                                  )
                                : const CircleAvatar(child: Icon(Icons.person)),
                            title: Text(
                              c.name,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              c.content,
                              style: const TextStyle(color: Colors.white),
                            ),
                          );
                        },
                      ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        hintText: '说点什么...',
                        hintStyle: TextStyle(color: Colors.white54),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.send_rounded, color: Colors.white),
                    onPressed: () async {
                      final text = controller.text.trim();
                      if (text.isEmpty) return;
                      await _mobileApi.addComment(
                        widget.vodId,
                        text,
                        mid: widget.mid,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      controller.dispose();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('加载评论失败：$e')));
    }
  }

  void _share() {
    final title = (_videoDetail?['vod_name'] ?? '视频').toString();
    Share.share(
      '$title ${_mobileApi.baseUrl}/v1/vod/detail?vod_id=${widget.vodId}',
    );
  }

  Future<void> _toggleFullScreen() async {
    if (_isFullScreen) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    if (mounted) setState(() => _isFullScreen = !_isFullScreen);
  }

  @override
  Widget build(BuildContext context) {
    final detail = _videoDetail;
    final title = (detail?['vod_name'] ?? '视频详情').toString();
    final cover = (detail?['vod_pic'] ?? '').toString();

    final player = _buildPlayer(cover);
    if (_isFullScreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(child: player),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0F1020),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: AppLoadingGif(size: 56))
            : _errorMessage != null && detail == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _errorMessage!,
                      style: const TextStyle(color: Colors.white70),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _fetchDetail,
                      child: const Text('重试'),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  SizedBox(height: 220, width: double.infinity, child: player),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: _toggleLike,
                              icon: Icon(
                                _isLiked
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                color: _isLiked
                                    ? Colors.redAccent
                                    : Colors.white,
                              ),
                            ),
                            IconButton(
                              onPressed: _toggleFavorite,
                              icon: Icon(
                                _isFavorited
                                    ? Icons.star_rounded
                                    : Icons.star_border_rounded,
                                color: _isFavorited
                                    ? Colors.amber
                                    : Colors.white,
                              ),
                            ),
                            IconButton(
                              onPressed: _share,
                              icon: const Icon(
                                Icons.share_rounded,
                                color: Colors.white,
                              ),
                            ),
                            IconButton(
                              onPressed: _openComments,
                              icon: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        if ((detail?['vod_blurb'] ?? '')
                            .toString()
                            .trim()
                            .isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              (detail?['vod_blurb'] ?? '').toString(),
                              style: const TextStyle(
                                color: Colors.white70,
                                height: 1.5,
                              ),
                            ),
                          ),
                        const SizedBox(height: 16),
                        _buildSources(),
                        const SizedBox(height: 12),
                        _buildEpisodes(),
                        if (_errorMessage != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: Colors.redAccent),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildPlayer(String cover) {
    final c = _controller;
    return Container(
      color: Colors.black,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (c != null && c.value.isInitialized)
            Center(
              child: AspectRatio(
                aspectRatio: c.value.aspectRatio == 0
                    ? 16 / 9
                    : c.value.aspectRatio,
                child: VideoPlayer(c),
              ),
            )
          else if (cover.isNotEmpty)
            Positioned.fill(
              child: CachedNetworkImage(
                imageUrl: cover,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          if (_playerLoading)
            const CircularProgressIndicator(color: Colors.white),
          if (!_playerLoading)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (c == null || !c.value.isInitialized) {
                    _startPlayback();
                    return;
                  }
                  if (c.value.isPlaying) {
                    c.pause();
                  } else {
                    c.play();
                  }
                  setState(() {});
                },
                child: const SizedBox.expand(),
              ),
            ),
          if (c != null &&
              c.value.isInitialized &&
              !c.value.isPlaying &&
              !_playerLoading)
            const IgnorePointer(
              child: Icon(
                Icons.play_circle_fill_rounded,
                color: Colors.white70,
                size: 56,
              ),
            ),
          Positioned(
            top: 8,
            left: 8,
            child: IconButton(
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
              ),
              onPressed: () {
                if (_isFullScreen) {
                  _toggleFullScreen();
                } else {
                  Navigator.of(context).maybePop();
                }
              },
            ),
          ),
          Positioned(
            right: 8,
            bottom: 8,
            child: IconButton(
              icon: Icon(
                _isFullScreen
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                color: Colors.white,
              ),
              onPressed: _toggleFullScreen,
            ),
          ),
          if (c != null && c.value.isInitialized)
            Positioned(
              left: 8,
              right: 48,
              bottom: 4,
              child: VideoProgressIndicator(
                c,
                allowScrubbing: true,
                colors: const VideoProgressColors(
                  playedColor: Color(0xFF7C6BFF),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSources() {
    if (_playFromList.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _playFromList.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final selected = i == _currentPlayFromIndex;
          return ChoiceChip(
            label: Text(_playFromList[i]),
            selected: selected,
            onSelected: (_) => _startPlayback(sourceIndex: i, episodeIndex: 0),
          );
        },
      ),
    );
  }

  Widget _buildEpisodes() {
    if (_playUrlsList.isEmpty) return const SizedBox.shrink();
    final episodes =
        _playUrlsList[_currentPlayFromIndex.clamp(0, _playUrlsList.length - 1)];
    if (episodes.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < episodes.length; i++)
          InkWell(
            onTap: () => _startPlayback(
              sourceIndex: _currentPlayFromIndex,
              episodeIndex: i,
            ),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: i == _currentEpisodeIndex
                    ? const Color(0xFF7C6BFF)
                    : Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                episodes[i]['name'] ?? '${i + 1}',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}

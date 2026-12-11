import 'dart:async';

import 'package:castscreen/castscreen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../core/api/mobile_api.dart';
import '../core/app_config.dart';
import '../core/format.dart';
import '../core/media_control_service.dart';
import '../core/models/video.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../reference/models/ads_model.dart';
import '../reference/page/download_page.dart';
import '../reference/services/download_manager.dart';

import '../widgets/player_danmaku.dart';
import '../widgets/player_settings_sheet.dart';
import '../widgets/state_views.dart';
import '../utils/sniff_webview.dart';

class DramaPlayerPage extends StatefulWidget {
  const DramaPlayerPage({
    super.key,
    required this.detail,
    this.initialSourceIndex = 0,
    this.initialEpisodeIndex = 0,
  });

  final VideoDetail detail;
  final int initialSourceIndex;
  final int initialEpisodeIndex;

  @override
  State<DramaPlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<DramaPlayerPage> {
  final MobileApi _api = MobileApi.instance;

  VideoPlayerController? _controller;
  late int _sourceIndex;
  late int _episodeIndex;
  bool _initializing = true;
  String? _error;
  bool _controlsVisible = true;
  bool _fullscreen = false;
  double _rate = 1.0;
  Timer? _hideTimer;
  Timer? _historyTimer;
  bool _savingHistory = false;
  String? _resolvedUrl;
  Device? _castDevice;
  bool _pipBusy = false;

  // 新增:画面比例 / 片头片尾 / 弹幕
  PlayerAspectMode _aspectMode = PlayerAspectMode.auto;
  SkipRange _skipRange = const SkipRange();
  bool _danmakuEnabled = true;
  final GlobalKey<PlayerDanmakuState> _danmakuKey = GlobalKey();
  Duration _position = Duration.zero;
  bool _introSkipped = false;
  bool _outroTriggered = false;

  // 亮度 / 音量手势
  double _brightness = 1;
  double _volume = 1;
  bool _gestureLeft = true;
  String? _gestureLabel;
  double _gestureValue = 0;
  Timer? _gestureTimer;

  // 历史续播
  bool _resumeHandled = false;
  int _loadGeneration = 0;

  static const String _prefsAspectKey = 'player_aspect_mode';
  static const String _prefsSkipIntroKey = 'player_skip_intro';
  static const String _prefsSkipOutroKey = 'player_skip_outro';
  static const String _prefsDanmakuKey = 'player_danmaku_enabled';

  VideoDetail get _detail => widget.detail;

  PlaySource? get _source {
    if (_detail.playSources.isEmpty) return null;
    final index = _sourceIndex < _detail.playSources.length ? _sourceIndex : 0;
    return _detail.playSources[index];
  }

  PlayEpisode? get _episode {
    final source = _source;
    if (source == null || source.episodes.isEmpty) return null;
    final index = _episodeIndex < source.episodes.length ? _episodeIndex : 0;
    return source.episodes[index];
  }

  @override
  void initState() {
    super.initState();
    _sourceIndex = widget.initialSourceIndex;
    _episodeIndex = widget.initialEpisodeIndex;
    _rate = 1.0;
    _restorePrefs();
    _load();
    _historyTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _saveHistory();
    });
  }

  Future<void> _restorePrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      final aspect = prefs.getString(_prefsAspectKey);
      _aspectMode = PlayerAspectMode.values.firstWhere(
        (m) => m.name == aspect,
        orElse: () => PlayerAspectMode.auto,
      );
      _skipRange = SkipRange(
        intro: prefs.getInt(_prefsSkipIntroKey) ?? 0,
        outro: prefs.getInt(_prefsSkipOutroKey) ?? 0,
      );
      _danmakuEnabled = prefs.getBool(_prefsDanmakuKey) ?? true;
    });
  }

  Future<void> _savePrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsAspectKey, _aspectMode.name);
    await prefs.setInt(_prefsSkipIntroKey, _skipRange.intro);
    await prefs.setInt(_prefsSkipOutroKey, _skipRange.outro);
    await prefs.setBool(_prefsDanmakuKey, _danmakuEnabled);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _gestureTimer?.cancel();
    _historyTimer?.cancel();
    _saveHistory();
    _controller?.dispose();
    if (_fullscreen) {
      _restoreSystemUi();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final source = _source;
    final episode = _episode;
    if (source == null || episode == null) {
      setState(() {
        _initializing = false;
        _error = '播放失败';
      });
      return;
    }

    setState(() {
      _initializing = true;
      _error = null;
    });
    _resumeHandled = false;

    try {
      final resolved = await _resolve(source, episode.url);
      if (!mounted) return;
      if (generation != _loadGeneration) return;
      final resolvedUrl = resolved?.trim() ?? '';
      if (_resolvedUrl != null && _resolvedUrl != resolvedUrl) {
        _resolvedUrl = null;
        final previous = _controller;
        _controller = null;
        await previous?.dispose();
      }
      if (!isValidPlayUrl(resolvedUrl)) {
        setState(() {
          _initializing = false;
          _error = '播放失败';
        });
        return;
      }

      final headers = <String, String>{
        if (source.referer.isNotEmpty) 'Referer': source.referer,
        'User-Agent':
            'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
      };

      final controller = VideoPlayerController.networkUrl(
        Uri.parse(resolvedUrl),
        httpHeaders: headers,
      );
      try {
        await controller.initialize();
      } catch (_) {
        await controller.dispose();
        rethrow;
      }
      if (generation != _loadGeneration || !mounted) {
        await controller.dispose();
        return;
      }
      try {
        await controller.setPlaybackSpeed(_rate);
        await controller.setVolume(_volume);
        await controller.play();
      } catch (_) {
        await controller.dispose();
        rethrow;
      }
      controller.addListener(_onPositionChanged);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      final old = _controller;
      _controller = controller;
      await old?.dispose();
      // 切集重置片头片尾跳过标记
      _introSkipped = _skipRange.intro == 0;
      _outroTriggered = false;
      setState(() {
        _resolvedUrl = resolvedUrl;
        _initializing = false;
      });
      _scheduleHide();
      _saveHistory();
      _offerResumeIfNeeded();
      unawaited(_pushCastUrl());
    } catch (error) {
      if (!mounted) return;
      if (generation != _loadGeneration) return;
      setState(() {
        _initializing = false;
        _error = '播放失败';
      });
    }
  }

  /// 每秒检测片头/片尾自动跳过 + 同步 _position 用于弹幕。
  void _onPositionChanged() {
    final c = _controller;
    if (c == null) return;
    if (c.value.hasError) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error = '播放失败';
      });
      return;
    }
    if (!c.value.isInitialized) return;
    _position = c.value.position;
    final duration = c.value.duration;
    final posMs = _position.inMilliseconds;
    final durMs = duration.inMilliseconds;
    if (durMs <= 0) return;

    // 片头:进入 [0, intro] 区间且未跳过 → 自动 seek 到 intro
    final introSec = _skipRange.intro;
    if (!_introSkipped && introSec > 0) {
      if (posMs >= 500 && posMs < introSec * 1000) {
        _introSkipped = true;
        c.seekTo(Duration(seconds: introSec));
        return;
      }
    }

    // 片尾:进入 [duration - outro, duration] 区间且未触发 → 下一集
    final outroSec = _skipRange.outro;
    if (!_outroTriggered && outroSec > 0 && durMs > outroSec * 1000 + 5000) {
      if (posMs >= durMs - outroSec * 1000) {
        _outroTriggered = true;
        _nextEpisode();
      }
    }
  }

  void _manualSkipIntro() {
    final c = _controller;
    if (c == null) return;
    _introSkipped = true;
    c.seekTo(Duration(seconds: _skipRange.intro));
  }

  void _manualSkipOutro() {
    _outroTriggered = true;
    _nextEpisode();
  }

  /// 进入播放器时,若已登录,从服务器历史找当前集是否有续播记录。
  Future<void> _offerResumeIfNeeded() async {
    if (_resumeHandled) return;
    _resumeHandled = true;
    if (!Session.instance.isLoggedIn) return;
    try {
      final list = await _api.fetchHistory(page: 1, limit: 50);
      final match = list.items.where(
        (e) => e.vodId == _detail.item.id && e.episodeIndex == _episodeIndex,
      );
      if (match.isEmpty) return;
      final item = match.first;
      final progress = item.progress;
      // 少于 30 秒或已看完(>=95%)不提示
      if (progress < 30) return;
      final dur = item.duration;
      if (dur > 0 && progress >= dur * 0.95) return;
      if (!mounted) return;
      _showResumeSheet(progress);
    } catch (_) {
      // 拉取失败静默忽略,不影响正常播放
    }
  }

  Future<void> _showResumeSheet(int seconds) async {
    final formatted = formatDuration(Duration(seconds: seconds));
    final result = await showGlassSheet<bool>(
      context,
      builder: (sheetContext) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '继续上次观看?',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: GlassPalette.ink,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '上次观看到 $formatted',
              style: const TextStyle(
                fontSize: 12.5,
                color: GlassPalette.inkSoft,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: GradientButton(
                label: '续播',
                icon: Icons.play_arrow_rounded,
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.of(sheetContext).pop(false),
              child: const Text(
                '从头开始',
                style: TextStyle(color: GlassPalette.inkSoft),
              ),
            ),
          ],
        );
      },
    );
    if (result == true) {
      await _controller?.seekTo(Duration(seconds: seconds));
    }
    _scheduleHide();
  }

  Future<String?> _resolve(PlaySource source, String raw) async {
    final value = raw.trim().replaceAll(r'\/', '/');
    if (value.isEmpty) return null;
    final needsParse = source.needsParse;
    final resolved = await _api.resolvePlayDetailed(
      value,
      customParseUrl: source.needsParse ? source.parseUrl : null,
      needsParse: needsParse,
      from: source.code.isNotEmpty ? source.code : source.show,
    );
    // 仅当后端选择/返回嗅探模式时才走 WebView 嗅探
    if (resolved.sniff && resolved.sniffUrl.isNotEmpty) {
      if (sniffWebViewSupported && mounted) {
        final sniff = await Navigator.of(context).push<SniffResult>(
          MaterialPageRoute(
            builder: (_) => SniffWebViewPage(
              sniffUrl: resolved.sniffUrl,
              conditions: resolved.conditions,
              exclude: resolved.exclude,
              headers: resolved.headers,
            ),
          ),
        );
        if (sniff != null && isValidPlayUrl(sniff.url)) return sniff.url;
      }
      // PC/不支持WebView时回退后端服务端嗅探
      final sniffed = await _api.resolvePlayDetailed(
        value,
        customParseUrl: source.needsParse ? source.parseUrl : null,
        needsParse: needsParse,
        from: source.code.isNotEmpty ? source.code : source.show,
      );
      if (isValidPlayUrl(sniffed.url) && !sniffed.sniff) return sniffed.url;
      return null;
    }
    return isValidPlayUrl(resolved.url) ? resolved.url : null;
  }

  void _showMoreSettings() {
    final controller = _controller;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        double currentSpeed = _rate;
        bool miniWindow = false;
        final speedOptions = <double>[0.75, 1.0, 1.25, 1.5, 2.0, 3.0];
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            Widget buildSettingItem({
              required IconData icon,
              required String title,
              Widget? trailing,
              VoidCallback? onTap,
            }) {
              return ListTile(
                onTap: onTap,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: Icon(icon, color: Colors.black87, size: 24),
                title: Text(
                  title,
                  style: const TextStyle(fontSize: 16, color: Colors.black87),
                ),
                trailing: trailing,
              );
            }

            return Container(
              decoration: const BoxDecoration(
                color: Color(0xFFF7F8FA),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              padding: const EdgeInsets.only(top: 12, bottom: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[400],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.speed, color: Colors.black87, size: 22),
                            SizedBox(width: 8),
                            Text(
                              '倍速',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: speedOptions.map((speed) {
                            final isSelected = currentSpeed == speed;
                            return GestureDetector(
                              onTap: () async {
                                currentSpeed = speed;
                                setSheet(() {});
                                setState(() => _rate = speed);
                                await controller?.setPlaybackSpeed(speed);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? Colors.white
                                      : const Color(0xFFF2F3F5),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isSelected
                                        ? Colors.black87
                                        : Colors.transparent,
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  '$speed',
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.black
                                        : Colors.black54,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        buildSettingItem(
                          icon: Icons.fullscreen_exit,
                          title: '清屏播放',
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() => _controlsVisible = false);
                          },
                        ),
                        const Divider(height: 1, indent: 50),
                        buildSettingItem(
                          icon: Icons.picture_in_picture_alt,
                          title: '小窗模式',
                          trailing: Switch(
                            value: miniWindow,
                            activeColor: Colors.white,
                            activeTrackColor: Colors.redAccent,
                            onChanged: (value) async {
                              setSheet(() => miniWindow = value);
                              Navigator.pop(ctx);
                              if (value) {
                                await _enterPictureInPicture();
                              }
                            },
                          ),
                        ),
                        const Divider(height: 1, indent: 50),
                        buildSettingItem(
                          icon: Icons.download_outlined,
                          title: '离线缓存',
                          trailing: const Icon(
                            Icons.arrow_forward_ios,
                            size: 16,
                            color: Colors.black26,
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            _showDownloadSheet();
                          },
                        ),
                        const Divider(height: 1, indent: 50),
                        buildSettingItem(
                          icon: Icons.cast,
                          title: '投屏',
                          trailing: const Icon(
                            Icons.arrow_forward_ios,
                            size: 16,
                            color: Colors.black26,
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            _openCastDevices();
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showDownloadSheet() {
    final source = _source;
    final episodes = source?.episodes ?? const <PlayEpisode>[];
    if (episodes.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('暂无可下载剧集')));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(ctx).brightness == Brightness.dark
                ? const Color(0xFF1E2238)
                : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '下载',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.45,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: GridView.builder(
                    shrinkWrap: true,
                    itemCount: episodes.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 2.6,
                        ),
                    itemBuilder: (context, index) {
                      final ep = episodes[index];
                      return GestureDetector(
                        onTap: () async {
                          Navigator.pop(ctx);
                          await _downloadEpisode(ep, index);
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.grey[100],
                            borderRadius: BorderRadius.circular(14),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            ep.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () async {
                            Navigator.pop(ctx);
                            await _downloadAllEpisodes(episodes);
                          },
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              '全部下载',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            Navigator.pop(ctx);
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const DownloadPage(),
                              ),
                            );
                          },
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              '查看下载页',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _downloadEpisode(PlayEpisode ep, int index) async {
    final allowDownload = await AdsManager.instance.maybeShowDownloadRewardAd();
    if (!allowDownload) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('请先观看激励视频后再下载')));
      }
      return;
    }
    await _enqueueDownload(ep, index);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已添加下载：${ep.name}')));
    }
  }

  Future<void> _downloadAllEpisodes(List<PlayEpisode> episodes) async {
    final allowDownload = await AdsManager.instance.maybeShowDownloadRewardAd();
    if (!allowDownload) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('请先观看激励视频后再下载')));
      }
      return;
    }
    var added = 0;
    for (var i = 0; i < episodes.length; i++) {
      final ok = await _enqueueDownload(episodes[i], i, silent: true);
      if (ok) added++;
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已添加 $added 个下载任务')));
    }
  }

  Future<bool> _enqueueDownload(
    PlayEpisode ep,
    int index, {
    bool silent = false,
  }) async {
    final source = _source;
    if (source == null) return false;
    final rawUrl = ep.url;
    if (rawUrl.isEmpty) return false;
    try {
      String url = rawUrl;
      Map<String, String> headers = <String, String>{};
      final normalized = rawUrl.trim();
      final lower = normalized.toLowerCase().split('?').first;
      final isDirect =
          lower.endsWith('.m3u8') ||
          lower.endsWith('.mp4') ||
          lower.endsWith('.flv') ||
          lower.endsWith('.mkv') ||
          lower.endsWith('.webm') ||
          lower.endsWith('.mov') ||
          lower.endsWith('.ts');
      if (!isDirect) {
        final needsParse = source.needsParse;
        final resolved = await _api.resolvePlayDetailed(
          normalized,
          customParseUrl: needsParse ? source.parseUrl : null,
          needsParse: needsParse,
          from: source.code.isNotEmpty ? source.code : source.show,
        );
        url = resolved.url.isNotEmpty ? resolved.url : normalized;
        headers = Map<String, String>.from(resolved.headers);
      }
      final isM3u8 = url.toLowerCase().split('?').first.endsWith('.m3u8');
      DownloadManager().addTask(
        DownloadTask(
          vodId: _detail.item.id.toString(),
          vodName: _detail.item.name,
          vodPic: _detail.item.pic,
          url: url,
          referer: headers['Referer'] ?? '',
          episode: ep.name.isNotEmpty ? ep.name : '第${index + 1}集',
          forceFormat: isM3u8 ? 'ts' : 'mp4',
          isM3U8: isM3u8,
          headers: headers,
          mid: 13,
          contentType: 'drama',
        ),
      );
      return true;
    } catch (e) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('下载失败：$e')));
      }
      return false;
    }
  }

  void _onPlayPause() {
    final controller = _controller;
    if (controller == null) return;
    final value = controller.value;
    if (value.isPlaying) {
      controller.pause();
      _saveHistory();
      setState(() => _controlsVisible = true);
      _hideTimer?.cancel();
    } else {
      if (value.position >= value.duration && value.duration > Duration.zero) {
        controller.seekTo(Duration.zero);
      }
      controller.play();
      _scheduleHide();
    }
    setState(() {});
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      final controller = _controller;
      if (controller != null && controller.value.isPlaying) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _scheduleHide();
  }

  Future<void> _toggleFullscreen() async {
    setState(() => _fullscreen = !_fullscreen);
    if (_fullscreen) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await _restoreSystemUi();
    }
  }

  Future<void> _restoreSystemUi() async {
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> _cycleRate() async {
    const rates = [1.0, 1.25, 1.5, 2.0, 0.75];
    final index = rates.indexOf(_rate);
    final next = rates[(index + 1) % rates.length];
    setState(() => _rate = next);
    await _controller?.setPlaybackSpeed(next);
  }

  Future<void> _pickAspectMode() async {
    final result = await showAspectModeSheet(context, current: _aspectMode);
    if (result == null) return;
    setState(() => _aspectMode = result);
    _savePrefs();
    _scheduleHide();
  }

  Future<void> _pickSkipRange() async {
    final result = await showSkipRangeSheet(context, current: _skipRange);
    if (result == null) return;
    setState(() {
      _skipRange = result;
      _introSkipped = result.intro == 0;
      _outroTriggered = false;
    });
    _savePrefs();
    _scheduleHide();
  }

  void _toggleDanmaku() {
    setState(() => _danmakuEnabled = !_danmakuEnabled);
    if (!_danmakuEnabled) _danmakuKey.currentState?.clear();
    _savePrefs();
    _scheduleHide();
  }

  Future<void> _sendDanmaku() async {
    if (!Session.instance.isLoggedIn) {
      showGlassMessage(context, '请先登录再发送弹幕');
      return;
    }
    await showDanmakuInputSheet(
      context,
      onSend: (text) async {
        await _danmakuKey.currentState?.sendLocal(text);
      },
    );
    _scheduleHide();
  }

  Future<void> _enterPictureInPicture() async {
    final controller = _controller;
    if (_pipBusy || controller == null || !controller.value.isInitialized) {
      return;
    }
    if (!MediaControlService.isAndroid) {
      showGlassMessage(context, '当前设备暂不支持系统画中画');
      return;
    }
    setState(() => _pipBusy = true);
    try {
      if (!await MediaControlService.supportsPictureInPicture()) {
        if (mounted) showGlassMessage(context, '设备或系统不支持画中画');
        return;
      }
      await controller.play();
      final aspectRatio = controller.value.aspectRatio <= 0
          ? 16 / 9
          : controller.value.aspectRatio;
      final entered = await MediaControlService.enterPictureInPicture(
        aspectRatio: aspectRatio,
      );
      if (!mounted) return;
      if (!entered) {
        showGlassMessage(context, '无法进入画中画，请检查系统权限设置');
      } else {
        setState(() => _controlsVisible = false);
      }
    } finally {
      if (mounted) setState(() => _pipBusy = false);
    }
  }

  Future<void> _openCastDevices() async {
    if (!MediaControlService.isAndroid) {
      showGlassMessage(context, 'DLNA 投屏目前仅支持 Android 设备');
      return;
    }
    final url = _resolvedUrl;
    if (_initializing || url == null || url.trim().isEmpty) {
      showGlassMessage(context, '请等待播放地址解析完成');
      return;
    }
    await showGlassSheet<void>(
      context,
      builder: (sheetContext) => _CastDeviceSheet(
        url: url,
        activeDevice: _castDevice,
        onCast: (device) {
          if (!mounted) return;
          setState(() => _castDevice = device);
          _controller?.pause();
        },
        onStopped: () {
          if (mounted) setState(() => _castDevice = null);
        },
      ),
    );
    _scheduleHide();
  }

  Future<void> _pushCastUrl() async {
    final device = _castDevice;
    final url = _resolvedUrl;
    if (device == null || url == null) return;
    try {
      await MediaControlService.castToDevice(device, url);
      if (mounted) showGlassMessage(context, '已将当前剧集推送到投屏设备');
    } catch (_) {
      if (mounted) showGlassMessage(context, '切换投屏剧集失败，请重新选择设备');
    }
  }

  Future<void> _pickEpisode() async {
    final picked = await showGlassSheet<List<int>>(
      context,
      builder: (sheetContext) => _EpisodePicker(
        detail: _detail,
        sourceIndex: _sourceIndex,
        episodeIndex: _episodeIndex,
        onPick: (sourceIndex, episodeIndex) {
          Navigator.of(sheetContext).pop([sourceIndex, episodeIndex]);
        },
      ),
    );
    if (picked == null || picked.length != 2) return;
    await _switchTo(picked[0], picked[1]);
  }

  Future<void> _switchTo(int sourceIndex, int episodeIndex) async {
    _saveHistory();
    setState(() {
      _sourceIndex = sourceIndex;
      _episodeIndex = episodeIndex;
      _initializing = true;
      _resolvedUrl = null;
      _error = null;
    });
    final old = _controller;
    _controller = null;
    await old?.dispose();
    await _load();
  }

  Future<void> _nextEpisode() async {
    final source = _source;
    if (source == null) return;
    if (_episodeIndex + 1 < source.episodes.length) {
      await _switchTo(_sourceIndex, _episodeIndex + 1);
      return;
    }
    if (_sourceIndex + 1 < _detail.playSources.length) {
      await _switchTo(_sourceIndex + 1, 0);
      return;
    }
    if (mounted) showGlassMessage(context, '已经是最后一集了');
  }

  Future<void> _saveHistory() async {
    if (_savingHistory) return;
    if (!Session.instance.isLoggedIn) return;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final source = _source;
    final position = controller.value.position;
    final duration = controller.value.duration;
    if (position.inSeconds <= 2 && duration.inSeconds <= 0) return;

    _savingHistory = true;
    try {
      await _api.addHistory(
        vodId: _detail.item.id,
        mid: AppConfig.dramaMid,
        episodeIndex: _episodeIndex,
        progress: position.inSeconds,
        duration: duration.inSeconds,
        playSource: source?.code ?? '',
      );
    } catch (_) {
      // 历史记录失败不影响播放。
    } finally {
      _savingHistory = false;
    }
  }

  void _onVerticalDragStart(DragStartDetails details) {
    final width = MediaQuery.of(context).size.width;
    _gestureLeft = details.localPosition.dx < width / 2;
    _gestureTimer?.cancel();
    _updateGestureIndicator();
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    final delta = -details.delta.dy / 220;
    setState(() {
      if (_gestureLeft) {
        _brightness = (_brightness + delta).clamp(0.05, 1.0);
        _gestureValue = _brightness;
      } else {
        _volume = (_volume + delta).clamp(0.0, 1.0);
        _gestureValue = _volume;
        _controller?.setVolume(_volume);
      }
    });
    _updateGestureIndicator();
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    _gestureTimer?.cancel();
    _gestureTimer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      setState(() => _gestureLabel = null);
    });
  }

  void _updateGestureIndicator() {
    _gestureLabel = _gestureLeft ? '亮度' : '音量';
  }

  Widget _buildGestureIndicator() {
    final value = _gestureValue.clamp(0.0, 1.0);
    final isBrightness = _gestureLeft;
    return LiquidGlass(
      radius: GlassPalette.radiusLg,
      blur: 24,
      tint: Colors.black.withValues(alpha: 0.5),
      borderColor: Colors.white.withValues(alpha: 0.16),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isBrightness ? Icons.brightness_6_rounded : Icons.volume_up_rounded,
            color: Colors.white,
            size: 26,
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: 120,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: 0.18),
                valueColor: const AlwaysStoppedAnimation(GlassPalette.accent),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${_gestureLabel ?? ''} ${(value * 100).round()}%',
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.black),
          if (controller != null && controller.value.isInitialized)
            Center(child: _buildVideoSurface(controller)),
          // 弹幕层(视频之上,控制条之下)
          if (controller != null && controller.value.isInitialized)
            PlayerDanmaku(
              key: _danmakuKey,
              vodId: _detail.item.id,
              episodeIndex: _episodeIndex,
              position: _position,
              isPlaying: controller.value.isPlaying,
              enabled: _danmakuEnabled,
            ),
          if (_brightness < 1)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(
                    alpha: (1 - _brightness) * 0.78,
                  ),
                ),
              ),
            ),
          if (_gestureLabel != null)
            Positioned.fill(
              child: IgnorePointer(
                child: Center(child: _buildGestureIndicator()),
              ),
            ),
          if (_initializing)
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                  SizedBox(height: 14),
                  Text(
                    '正在解析播放地址',
                    style: TextStyle(
                      fontSize: 12,
                      color: GlassPalette.inkFaint,
                    ),
                  ),
                ],
              ),
            ),
          if (_error != null)
            _PlayerError(
              message: '播放失败',
              onRetry: _load,
              onBack: () => Navigator.of(context).maybePop(),
            ),
          if (controller != null && controller.value.isInitialized)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
                onLongPress: _showMoreSettings,
                onVerticalDragStart: _onVerticalDragStart,
                onVerticalDragUpdate: _onVerticalDragUpdate,
                onVerticalDragEnd: _onVerticalDragEnd,
                onDoubleTap: () async {
                  if (controller.value.isPlaying) {
                    await controller.pause();
                  } else {
                    await controller.play();
                  }
                  setState(() {});
                },
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: _controlsVisible ? 1 : 0,
                  child: IgnorePointer(
                    ignoring: !_controlsVisible,
                    child: ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: controller,
                      builder: (context, value, _) {
                        return _buildControls(value);
                      },
                    ),
                  ),
                ),
              ),
            ),
          // 浮动跳过按钮(仅控制条隐藏时显示)
          if (controller != null && controller.value.isInitialized)
            ..._buildFloatingSkips(controller),
        ],
      ),
    );
  }

  /// 根据 _aspectMode 渲染视频画面。
  Widget _buildVideoSurface(VideoPlayerController controller) {
    final rawAspect = controller.value.aspectRatio <= 0
        ? 16 / 9
        : controller.value.aspectRatio;
    switch (_aspectMode) {
      case PlayerAspectMode.auto:
        return AspectRatio(
          aspectRatio: rawAspect,
          child: VideoPlayer(controller),
        );
      case PlayerAspectMode.fill:
        return SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(
              width: rawAspect * 100,
              height: 100,
              child: VideoPlayer(controller),
            ),
          ),
        );
      case PlayerAspectMode.cover:
        return SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: rawAspect * 100,
              height: 100,
              child: VideoPlayer(controller),
            ),
          ),
        );
      case PlayerAspectMode.ratio169:
        return AspectRatio(
          aspectRatio: 16 / 9,
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: rawAspect * 100,
              height: 100,
              child: VideoPlayer(controller),
            ),
          ),
        );
      case PlayerAspectMode.ratio43:
        return AspectRatio(
          aspectRatio: 4 / 3,
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: rawAspect * 100,
              height: 100,
              child: VideoPlayer(controller),
            ),
          ),
        );
    }
  }

  /// 浮动跳过按钮(片头区间/片尾区间各一个)。
  List<Widget> _buildFloatingSkips(VideoPlayerController controller) {
    if (_controlsVisible) return const [];
    final introSec = _skipRange.intro;
    final outroSec = _skipRange.outro;
    final posMs = _position.inMilliseconds;
    final durMs = controller.value.duration.inMilliseconds;
    final widgets = <Widget>[];

    if (introSec > 0 &&
        !_introSkipped &&
        posMs >= 0 &&
        posMs < introSec * 1000) {
      widgets.add(
        Positioned(
          right: 24,
          top: 80,
          child: _FloatingSkipButton(label: '跳过片头', onTap: _manualSkipIntro),
        ),
      );
    }
    if (outroSec > 0 &&
        !_outroTriggered &&
        durMs > outroSec * 1000 + 5000 &&
        posMs >= durMs - outroSec * 1000) {
      widgets.add(
        Positioned(
          right: 24,
          bottom: 80,
          child: _FloatingSkipButton(label: '跳过片尾', onTap: _manualSkipOutro),
        ),
      );
    }
    return widgets;
  }

  Widget _buildControls(VideoPlayerValue value) {
    final duration = value.duration;
    final position = value.position > duration ? duration : value.position;
    final max = duration.inSeconds.toDouble();
    final current = position.inSeconds
        .toDouble()
        .clamp(0.0, max <= 0 ? 1.0 : max)
        .toDouble();
    final episode = _episode;
    final source = _source;
    final title = episode == null
        ? _detail.item.name
        : '${_detail.item.name} · ${episode.name}';

    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x99000000), Color(0x00000000), Color(0xCC000000)],
              stops: [0, 0.42, 1],
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
            child: Column(
              children: [
                Row(
                  children: [
                    GlassIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      size: 40,
                      iconSize: 18,
                      onTap: () async {
                        if (_fullscreen) {
                          await _toggleFullscreen();
                        } else {
                          Navigator.of(context).maybePop();
                        }
                      },
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                          if (source != null)
                            Text(
                              '${source.show} · 第 ${_episodeIndex + 1} 集',
                              style: const TextStyle(
                                fontSize: 10,
                                color: GlassPalette.inkFaint,
                              ),
                            ),
                        ],
                      ),
                    ),
                    GlassIconButton(
                      icon: _castDevice == null
                          ? Icons.cast_rounded
                          : Icons.cast_connected_rounded,
                      size: 40,
                      iconSize: 21,
                      onTap: _openCastDevices,
                    ),
                    const SizedBox(width: 8),
                    GlassIconButton(
                      icon: Icons.picture_in_picture_alt_rounded,
                      size: 40,
                      iconSize: 20,
                      onTap: _pipBusy ? null : _enterPictureInPicture,
                    ),
                    const SizedBox(width: 8),
                    GlassIconButton(
                      icon: Icons.playlist_play_rounded,
                      size: 40,
                      iconSize: 22,
                      onTap: _pickEpisode,
                    ),
                    const SizedBox(width: 8),
                    GlassIconButton(
                      icon: _fullscreen
                          ? Icons.fullscreen_exit_rounded
                          : Icons.fullscreen_rounded,
                      size: 40,
                      iconSize: 22,
                      onTap: _toggleFullscreen,
                    ),
                  ],
                ),
                const Spacer(),
                GestureDetector(
                  onTap: _onPlayPause,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: GlassPalette.primaryGradient,
                      boxShadow: [
                        BoxShadow(
                          color: GlassPalette.accent.withValues(alpha: 0.35),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Icon(
                      value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 38,
                      color: const Color(0xFF00131A),
                    ),
                  ),
                ),
                const Spacer(),
                LiquidGlass(
                  radius: GlassPalette.radiusLg,
                  blur: 24,
                  tint: Colors.black.withValues(alpha: 0.34),
                  borderColor: Colors.white.withValues(alpha: 0.16),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Slider(
                        value: max <= 0 ? 0 : current,
                        max: max <= 0 ? 1 : max,
                        onChanged: max <= 0
                            ? null
                            : (value) {
                                _controller?.seekTo(
                                  Duration(seconds: value.round()),
                                );
                              },
                        onChangeEnd: (_) => _scheduleHide(),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          children: [
                            Text(
                              formatDuration(position),
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: GlassPalette.inkSoft,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const Text(
                              '  /  ',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: GlassPalette.inkFaint,
                              ),
                            ),
                            Text(
                              formatDuration(duration),
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: GlassPalette.inkFaint,
                              ),
                            ),
                            const Spacer(),
                            if (value.isBuffering)
                              const Padding(
                                padding: EdgeInsets.only(right: 10),
                                child: SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                  ),
                                ),
                              ),
                            TextButton(
                              onPressed: _cycleRate,
                              style: TextButton.styleFrom(
                                minimumSize: Size.zero,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                foregroundColor: GlassPalette.accent,
                              ),
                              child: Text(
                                _rate == 1.0
                                    ? '倍速'
                                    : '${_rate.toStringAsFixed(_rate == 1.0 ? 0 : 2)}x',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                            // 画面比例
                            IconButton(
                              onPressed: _pickAspectMode,
                              icon: Icon(
                                _aspectMode.icon,
                                size: 18,
                                color: GlassPalette.inkSoft,
                              ),
                              visualDensity: VisualDensity.compact,
                              tooltip: '画面比例',
                            ),
                            // 片头片尾
                            IconButton(
                              onPressed: _pickSkipRange,
                              icon: const Icon(
                                Icons.fast_forward_rounded,
                                size: 18,
                                color: GlassPalette.inkSoft,
                              ),
                              visualDensity: VisualDensity.compact,
                              tooltip: '片头片尾',
                            ),
                            // 弹幕开关
                            IconButton(
                              onPressed: _toggleDanmaku,
                              icon: Icon(
                                _danmakuEnabled
                                    ? Icons.subtitles_rounded
                                    : Icons.subtitles_off_rounded,
                                size: 18,
                                color: _danmakuEnabled
                                    ? GlassPalette.accent
                                    : GlassPalette.inkFaint,
                              ),
                              visualDensity: VisualDensity.compact,
                              tooltip: '弹幕',
                            ),
                            // 发弹幕
                            if (_danmakuEnabled)
                              IconButton(
                                onPressed: _sendDanmaku,
                                icon: const Icon(
                                  Icons.edit_note_rounded,
                                  size: 18,
                                  color: GlassPalette.inkSoft,
                                ),
                                visualDensity: VisualDensity.compact,
                                tooltip: '发弹幕',
                              ),
                            const SizedBox(width: 2),
                            TextButton.icon(
                              onPressed: _nextEpisode,
                              icon: const Icon(
                                Icons.skip_next_rounded,
                                size: 18,
                              ),
                              label: const Text('下一集'),
                              style: TextButton.styleFrom(
                                minimumSize: Size.zero,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                foregroundColor: GlassPalette.ink,
                                textStyle: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CastDeviceSheet extends StatefulWidget {
  const _CastDeviceSheet({
    required this.url,
    required this.activeDevice,
    required this.onCast,
    required this.onStopped,
  });

  final String url;
  final Device? activeDevice;
  final ValueChanged<Device> onCast;
  final VoidCallback onStopped;

  @override
  State<_CastDeviceSheet> createState() => _CastDeviceSheetState();
}

class _CastDeviceSheetState extends State<_CastDeviceSheet> {
  List<Device> _devices = const [];
  bool _loading = true;
  String? _busyId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _discover();
  }

  String _deviceId(Device device) {
    final udn = device.spec.udn.trim();
    return udn.isEmpty ? device.spec.URLBase : udn;
  }

  String _deviceName(Device device) {
    final name = device.spec.friendlyName.trim();
    return name.isEmpty ? 'DLNA 设备' : name;
  }

  Future<void> _discover() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final devices = await MediaControlService.discoverCastDevices();
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '设备搜索失败：${error.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  Future<void> _cast(Device device) async {
    if (_busyId != null) return;
    setState(() {
      _busyId = _deviceId(device);
      _error = null;
    });
    try {
      await MediaControlService.castToDevice(device, widget.url);
      widget.onCast(device);
      if (!mounted) return;
      showGlassMessage(context, '已投屏到 ${_deviceName(device)}');
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = '投屏失败：${error.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  Future<void> _stopCasting() async {
    final device = widget.activeDevice;
    if (device == null || _busyId != null) return;
    setState(() => _busyId = _deviceId(device));
    try {
      await MediaControlService.stopCasting(device);
      widget.onStopped();
      if (!mounted) return;
      showGlassMessage(context, '已停止投屏');
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _error = '停止投屏失败：${error.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.activeDevice;
    return SizedBox(
      height: 480,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'DLNA 投屏',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: GlassPalette.ink,
                  ),
                ),
              ),
              GlassIconButton(
                icon: Icons.refresh_rounded,
                size: 36,
                iconSize: 18,
                onTap: _loading || _busyId != null ? null : _discover,
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '请确保手机与电视连接同一 Wi-Fi',
            style: TextStyle(fontSize: 11.5, color: GlassPalette.inkFaint),
          ),
          if (active != null) ...[
            const SizedBox(height: 14),
            GlassCard(
              color: GlassPalette.accent.withValues(alpha: 0.08),
              child: Row(
                children: [
                  const Icon(
                    Icons.cast_connected_rounded,
                    color: GlassPalette.accent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _deviceName(active),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: GlassPalette.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          '正在投屏，切换剧集会自动同步',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: GlassPalette.inkFaint,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _busyId == null ? _stopCasting : null,
                    child: Text(_busyId == null ? '停止' : '处理中'),
                  ),
                ],
              ),
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                _error!,
                style: const TextStyle(fontSize: 11, color: GlassPalette.pink),
              ),
            ),
          const SizedBox(height: 12),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const GlassLoading(label: '正在搜索局域网设备');
    if (_devices.isEmpty) {
      return const GlassEmpty(
        message: '未发现支持 DLNA 的设备\n可检查 Wi-Fi 后点击右上角重试',
        icon: Icons.cast_rounded,
      );
    }
    return ListView.separated(
      itemCount: _devices.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final device = _devices[index];
        final id = _deviceId(device);
        final selected =
            widget.activeDevice != null &&
            _deviceId(widget.activeDevice!) == id;
        final busy = _busyId == id;
        final subtitle = device.spec.modelName.trim().isNotEmpty
            ? device.spec.modelName
            : device.spec.manufacturer;
        return GlassCard(
          onTap: _busyId == null ? () => _cast(device) : null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(
                selected ? Icons.cast_connected_rounded : Icons.tv_rounded,
                color: selected ? GlassPalette.accent : GlassPalette.inkSoft,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _deviceName(device),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: GlassPalette.ink,
                      ),
                    ),
                    if (subtitle.trim().isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: GlassPalette.inkFaint,
                        ),
                      ),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.chevron_right_rounded,
                  size: 20,
                  color: selected ? GlassPalette.accent : GlassPalette.inkFaint,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _EpisodePicker extends StatelessWidget {
  const _EpisodePicker({
    required this.detail,
    required this.sourceIndex,
    required this.episodeIndex,
    required this.onPick,
  });

  final VideoDetail detail;
  final int sourceIndex;
  final int episodeIndex;
  final void Function(int sourceIndex, int episodeIndex) onPick;

  @override
  Widget build(BuildContext context) {
    final safeSource = sourceIndex < detail.playSources.length
        ? sourceIndex
        : 0;
    final source = detail.playSources[safeSource];
    return SizedBox(
      height: 460,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '选择线路与剧集',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: GlassPalette.ink,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: detail.playSources.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = detail.playSources[index];
                return GlassPill(
                  label: item.show,
                  icon: Icons.hd_rounded,
                  compact: true,
                  selected: index == safeSource,
                  onTap: () => onPick(index, 0),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.only(bottom: 10),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 2.1,
              ),
              itemCount: source.episodes.length,
              itemBuilder: (context, index) {
                final episode = source.episodes[index];
                final selected = index == episodeIndex;
                return GestureDetector(
                  onTap: () => onPick(safeSource, index),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: selected
                          ? GlassPalette.accent.withValues(alpha: 0.9)
                          : Colors.white.withValues(alpha: 0.08),
                      border: Border.all(
                        color: selected
                            ? Colors.transparent
                            : Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Text(
                      episode.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected
                            ? const Color(0xFF00131A)
                            : GlassPalette.inkSoft,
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
  }
}

class _PlayerError extends StatelessWidget {
  const _PlayerError({
    required this.message,
    required this.onRetry,
    required this.onBack,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 30),
          child: LiquidGlass(
            radius: GlassPalette.radiusLg,
            blur: 24,
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
            tint: Colors.black.withValues(alpha: 0.4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.videocam_off_rounded,
                  size: 36,
                  color: GlassPalette.pink,
                ),
                const SizedBox(height: 14),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: GlassPalette.inkSoft,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GlassPill(
                      label: '返回',
                      icon: Icons.arrow_back_rounded,
                      onTap: onBack,
                    ),
                    const SizedBox(width: 12),
                    GlassPill(
                      label: '重试',
                      icon: Icons.refresh_rounded,
                      selected: true,
                      onTap: onRetry,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 浮动"跳过片头/片尾"按钮。
class _FloatingSkipButton extends StatelessWidget {
  const _FloatingSkipButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: GlassPalette.primaryGradient,
          boxShadow: [
            BoxShadow(
              color: GlassPalette.accent.withValues(alpha: 0.32),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF00131A),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.fast_forward_rounded,
              size: 16,
              color: Color(0xFF00131A),
            ),
          ],
        ),
      ),
    );
  }
}

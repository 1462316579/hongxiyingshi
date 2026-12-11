import 'package:idsfun/mobile/core/app_log.dart';
import 'package:idsfun/mobile/reference/utils/navigation_guard.dart';
import 'package:idsfun/mobile/reference/utils/watch_room_events.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../widgets/app_loading_gif.dart';

import '../ads/ads_config.dart';
import '../models/ads_model.dart';
import '../widgets/custom_ad_widget.dart';

import 'package:flutter/services.dart';
import 'package:idsfun/mobile/reference/services/api/ssl_management.dart';
import 'package:idsfun/mobile/reference/services/media_control_service.dart';
import 'package:idsfun/mobile/core/api/mobile_api.dart';
import 'package:idsfun/mobile/utils/sniff_webview.dart';
import 'package:idsfun/mobile/core/session.dart';
import 'package:idsfun/mobile/reference/services/media_share.dart';
import 'package:idsfun/mobile/reference/page/models/mediakit_video_controller.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';

import 'dart:async';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';

import 'package:idsfun/mobile/reference/page/models/video_streaming.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:http/http.dart' as http;
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';

import 'dart:ui';

import 'package:castscreen/castscreen.dart';
import 'package:idsfun/mobile/reference/models/user_model.dart';
import 'package:idsfun/mobile/reference/page/models/color_models.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:idsfun/mobile/reference/page/download_page.dart';

import '../services/download_manager.dart';

import 'package:idsfun/mobile/pages/login_page.dart';
import 'package:idsfun/mobile/core/navigation.dart';
import 'package:idsfun/mobile/reference/page/watch_together_page.dart';
import 'package:idsfun/mobile/reference/utils/responsive.dart';
import 'package:idsfun/mobile/reference/utils/platform_support.dart';
import 'package:idsfun/mobile/reference/utils/app_icons.dart';
import 'package:idsfun/mobile/reference/page/watch_room_page.dart';
import 'package:idsfun/mobile/reference/widgets/glass_style.dart';

enum AspectRatioMode { auto, stretch, cover, ratio16_9, ratio9_16, ratio4_3 }

/// 市面常见视频/流媒体扩展名。无扩展名的 CDN 签名链接仍交给 HTTP 探测。
const List<String> _mediaFileExtensions = [
  '.mp4',
  '.m4v',
  '.mov',
  '.mkv',
  '.webm',
  '.flv',
  '.f4v',
  '.avi',
  '.wmv',
  '.mpg',
  '.mpeg',
  '.mpeg4',
  '.m2ts',
  '.mts',
  '.ts',
  '.3gp',
  '.3g2',
  '.ogv',
  '.ogg',
  '.m3u8',
  '.mpd',
  '.m4a',
  '.mp3',
  '.aac',
];

class VideoBlurbDetailPage extends StatelessWidget {
  final String title;
  final String blurb;

  const VideoBlurbDetailPage({
    super.key,
    required this.title,
    required this.blurb,
  });
  //101
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF1A1C24)
          : const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1A1C24)
            : const Color(0xFFF8F9FC),
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            AppIcons.back,
            color: Theme.of(context).colorScheme.onSurface,
            size: 22,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          title,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 18,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16.0),
        child: Text(
          blurb,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 14,
            height: 1.5,
          ),
        ),
      ),
    );
  }
}

class _PlayingWaveIcon extends StatefulWidget {
  final Color color;
  final double size;

  const _PlayingWaveIcon({required this.color, this.size = 14});

  @override
  State<_PlayingWaveIcon> createState() => _PlayingWaveIconState();
}

class _PlayingWaveIconState extends State<_PlayingWaveIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size + 6,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _bar(0.0),
              const SizedBox(width: 2),
              _bar(0.28),
              const SizedBox(width: 2),
              _bar(0.56),
            ],
          );
        },
      ),
    );
  }

  Widget _bar(double phase) {
    final v =
        (math.sin((_controller.value * 2 * math.pi) + (phase * 2 * math.pi)) +
            1) /
        2;
    final minH = widget.size * 0.28;
    final h = minH + (v * (widget.size - minH));
    return Container(
      width: 3,
      height: h,
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: BorderRadius.circular(1.5),
      ),
    );
  }
}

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

class _VideoDetailPageState extends State<VideoDetailPage>
    with TickerProviderStateMixin {
  final OvoApiManager _apiManager = OvoApiManager();
  final ScrollController _episodeScrollController = ScrollController();
  final ScrollController _mainScrollController = ScrollController();

  // 画中画状态：Android 复用原播放器，iOS 临时使用 AVPlayer PiP 并在退出后同步进度。
  final GlobalKey _pipVideoKey = GlobalKey();
  StreamSubscription<bool>? _pipStateSubscription;
  bool _isInPip = false;
  bool _resumeAfterIosPip = false;

  // 视频详情数据1
  Map<String, dynamic>? _videoDetail;
  bool _isLoading = true;
  String? _errorMessage;

  // 视频播放器相关1
  MediaKitVideoController? _videoPlayerController;
  BoxFit _videoFit = BoxFit.contain;
  double _videoAspectRatio = 16 / 9;
  bool _isPlayerInitializing = false;
  bool _autoStartedPlayback = false;
  // 推荐内容延后渲染，减少详情页首屏压力
  bool _showRecommendations = false;
  bool _isPlaying = false;
  // TV 默认以全屏横屏方式进入播放器。
  bool _isFullScreen = false;
  String _currentPlayUrl = '';
  bool _videoStarted = false;

  // 新增：播放器信息map
  final Map<String, dynamic> _playerMap = {};

  // 新增：自动播放下一集标志
  final bool _autoPlayNextEpisode = true;

  // 新增：视频播放完成标志

  // 播放源和选集相关
  List<String> _playFromList = [];
  int _currentPlayFromIndex = 0;

  List<List<Map<String, String>>> _playUrlsList = []; // 所有播放源的播放地址列表
  int _currentEpisodeIndex = 0; // 当前选中的集数索引
  int _maxEpisodes = 0; // 最大集数

  // 选集弹窗控制
  bool _isReverseSort = false;

  // 详情展开控制
  late AnimationController _animationController;

  // 评论相关
  bool _isLoadingComments = false;
  List<dynamic> _commentList = [];
  String? _commentErrorMessage;
  final TextEditingController _commentInputController = TextEditingController();
  int? _replyToCommentId;
  String? _replyToName;
  bool _isSubmittingComment = false;

  // 当前选中的标签（详情/评论/影评）
  String _currentTab = '详情';
  final Set<int> _builtTabs = <int>{0};

  // 播放器高度
  final double _playerHeight = 220.0;

  // 控制器显示状态
  bool _showControls = true;
  Timer? _controlsTimer;

  // 主题色
  final Color _primaryColor = kPrimaryColor;
  final Color _secondaryTextColor = kSecondaryTextColor;

  // 弹幕相关
  DanmakuController? _danmakuController;
  bool _danmakuEnabled = true;
  bool _isLoadingDanmaku = false;
  String? _danmakuErrorMessage;
  List<Map<String, dynamic>> _danmakuItems = [];
  int _currentVideoPosition = 0;
  Timer? _danmakuTimer;
  final GlobalKey _danmuKey = GlobalKey();
  bool _danmakuRunning = true;
  final TextEditingController _danmakuInputController = TextEditingController();

  // 播放器错误重试计数
  int _playerErrorRetryCount = 0;

  // 异步操作取消标记
  bool _isSwitchingEpisode = false;
  bool _isSwitchingPlayFrom = false;

  // 防止重复初始化
  String? _lastInitializedUrl;

  // 当前播放地址的请求头/原始地址，重试和降级时必须保留，否则防盗链源会失败。
  Map<String, String> _currentHeaders = const <String, String>{};
  String? _currentRawUrl;

  // 全屏状态监听

  // 自定义进度条
  double _videoProgress = 0.0; // 视频进度比例 0.0-1.0
  Timer? _progressUpdateTimer;

  // 自定义控制器拖动进度

  // 视频总时长缓存

  // 新增：资源释放锁，防止多次释放
  bool _isDisposingResources = false;

  // 新增：播放器初始化锁，防止并发初始化
  Completer<bool>? _playerInitializationCompleter;

  // 新增：播放速度
  double _playbackSpeed = 1.0;
  double _longPressSpeed = 2.0;
  final List<double> _speedOptions = [
    0.25,
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    1.75,
    2.0,
    2.25,
    2.5,
    3.0,
    4.0,
    5.0,
  ];

  // 片头片尾（按剧集/影片ID记忆）
  bool _skipIntroOutroEnabled = false;
  int _introSeconds = 0;
  int _outroSeconds = 0;
  bool _skipAppliedForCurrentEpisode = false;
  bool _outroSkipTriggered = false;

  // 定时关闭
  String _sleepTimerMode = 'off'; // off, 30, 60, end, custom
  DateTime? _sleepTimerAt;
  Timer? _sleepTimer;

  // 手势相关变量
  int _seekStartPosition = 0;

  // 在 _VideoDetailPageState 类中添加：
  int _switchEpisodeToken = 0;

  // 新增：画面设置模式枚举
  AspectRatioMode _aspectRatioMode = AspectRatioMode.auto;

  // 控件锁定状态
  bool _isLocked = false;

  // 在_VideoDetailPageState中添加变量
  double _brightnessValue = 0.5;
  double _volumeValue = 0.5;
  bool _brightnessIndicator = false;
  bool _volumeIndicator = false;
  Timer? _brightnessTimer;
  Timer? _volumeTimer;
  String? _gestureType;
  Offset _initialFocalPoint = Offset.zero;
  late final VolumeController _volumeController;
  StreamSubscription<double>? _volumeSubscription;

  // 横向拖动快进/快退相关变量
  double? _horizontalDragStartDx;
  int _seekOffsetSeconds = 0;
  bool _showSeekIndicator = false;

  // 新增：提前解析下集url
  String? _preResolvedNextUrl;
  String? _preResolvedNextRawUrl;
  Map<String, String> _preResolvedNextHeaders = const <String, String>{};
  int? _preResolvedNextIndex;

  // 长按2倍速相关
  bool _showSpeedTip = false;
  double _lastPlaybackSpeed = 1.0;
  AnimationController? _speedTipAnimController;
  Animation<double>? _speedTipAnim;

  // 自动切集标志,暂时没用1

  bool _danmakuMassiveMode = true;
  double _danmakuOpacity = 1.0;
  double _danmakuFontSize = 19;
  final int _danmakuFontWeight = 7;
  final bool _danmakuHideScroll = false;
  final bool _danmakuHideTop = false;
  final bool _danmakuHideBottom = false;
  final bool _danmakuHideSpecial = false;
  final bool _danmakuSafeArea = false;
  double _danmakuStrokeWidth = 0.8;
  double _danmakuDuration = 10.0;
  final double _danmakuStaticDuration = 5.0;
  double _danmakuLineHeight = 1.5;
  // Timer? _danmakuTimer;

  // 投屏相关变量
  List<Device> _castDevices = [];
  bool _isLoadingDevices = false;
  String? _castError;
  Device? _activeCastDevice;
  String _lastCastUrl = '';

  late final PageController _pageController;
  double _tabIndicatorPosition = 0.0; // 0为详情，1为评论，2为影评

  double? _averageScore;
  bool _isLoadingScore = false;

  // 影评（对接视频详情打分机制）
  int _scoreNum = 0;
  double _myScore = 0.0;
  final TextEditingController _reviewController = TextEditingController();
  final FocusNode _reviewFocusNode = FocusNode();

  bool _isSubmittingScore = false;
  bool _hasRated = false;
  bool _isFetchingScoreDetails = false;
  Map<int, int> _scoreDistribution = {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
  List<dynamic> _reviewList = [];
  bool _isLoadingReviews = false;
  final Set<int> _likedReviewIds = <int>{};
  final Set<int> _reportedReviewIds = <int>{};

  int? _initEpisodeIndex;
  String? _initPlayFrom;
  int? _initPositionSeconds;

  // 新增：首次播放标志
  bool _isFirstPlay = true;

  final Battery _battery = Battery();
  int _batteryLevel = 100;
  BatteryState _batteryState = BatteryState.full;
  String _currentTime = '';
  Timer? _batteryTimer;

  int? _watchingCount;
  Timer? _watchingTimer;

  /// 防止快速连点“建房间”重复创建多个房间。
  bool _isCreatingWatchRoom = false;

  double _danmakuDurationOrigin = 10.0; // 记录原始弹幕速度

  bool _isDraggingProgress = false;
  double _dragProgress = 0.0;

  bool _isFavorited = false;
  bool _isLiked = false;

  OverlayEntry? _downloadOverlayEntry;
  Timer? _downloadOverlayTimer;

  // 1. state加字段
  Map<String, String> _downloadedEpisodes = {};

  // 更新弹幕参数
  void _updateDanmakuOption({
    double? opacity,
    double? fontSize,
    double? duration,
    bool? massiveMode,
    bool? safeArea,
    double? strokeWidth,
    double? staticDuration,
    double? lineHeight,
  }) {
    _danmakuController?.updateOption(
      _danmakuController!.option.copyWith(
        fontSize: fontSize ?? _danmakuFontSize,
        duration: duration ?? _danmakuDuration,
        staticDuration: staticDuration ?? _danmakuStaticDuration,
        strokeWidth: strokeWidth ?? _danmakuStrokeWidth,
        massiveMode: massiveMode ?? _danmakuMassiveMode,
        hideScroll: _danmakuHideScroll,
        hideTop: _danmakuHideTop,
        hideBottom: _danmakuHideBottom,
        safeArea: safeArea ?? _danmakuSafeArea,
        lineHeight: lineHeight ?? _danmakuLineHeight,
      ),
    );
    if (opacity != null) {
      setState(() {
        _danmakuOpacity = opacity;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    // 播放/详情页广告策略：激励视频优先（按间隔，-1不展示），否则按插屏间隔次数。
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      AdsManager.instance.maybeShowDetailAd();
    });
    // 历史记录检测：如果未传递初始参数，则自动检测历史记录
    if (widget.initialEpisodeIndex == null &&
        widget.initialPlayFrom == null &&
        widget.initialPositionSeconds == null) {
      final list = UserStore().watchHistory
          .where((item) => item.videoId == widget.vodId.toString())
          .toList();
      final history = list.isNotEmpty ? list.first : null;
      if (history != null) {
        _initEpisodeIndex = history.episodeIndex;
        _initPlayFrom = history.playFrom;
        _initPositionSeconds = history.positionSeconds;
      } else {
        _initEpisodeIndex = null;
        _initPlayFrom = null;
        _initPositionSeconds = null;
      }
    } else {
      _initEpisodeIndex = widget.initialEpisodeIndex;
      _initPlayFrom = widget.initialPlayFrom;
      _initPositionSeconds = widget.initialPositionSeconds;
    }
    _loadSkipSettings();
    _pageController = PageController(initialPage: _currentTab == '详情' ? 0 : 1);
    _tabIndicatorPosition = _currentTab == '详情' ? 0.0 : 1.0;
    _pageController.addListener(() {
      if (!mounted) return;
      final pos = _pageController.page;
      if (pos == null || pos == _tabIndicatorPosition) return;
      setState(() {
        _tabIndicatorPosition = pos;
      });
    });
    _fetchVideoDetail();
    _fetchAverageScore();
    _listenPipState();

    // 初始化动画控制器
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    // 启用屏幕常亮（桌面端无此能力）
    if (!isDesktopPlatform) WakelockPlus.enable();

    // 设置状态栏为透明
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    // 记录当前屏幕方向
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {}
    });

    // 启动进度条更新定时器
    _startProgressUpdateTimer();
    _initBrightness();
    _initVolumeController();

    _speedTipAnimController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 200),
    );
    _speedTipAnim = CurvedAnimation(
      parent: _speedTipAnimController!,
      curve: Curves.easeInOut,
    );

    _initBatteryAndTime();
    // 首次观看人数延后获取，避免进页瞬间并发请求过多
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) _fetchWatchingCount();
    });
    _watchingTimer = Timer.periodic(
      Duration(minutes: 4),
      (_) => _fetchWatchingCount(),
    );
    _checkDownloadedEpisodes();
  }

  void _checkDownloadedEpisodes() {
    final vodIdStr = widget.vodId.toString();
    final list = DownloadHelper.getDownloadedEpisodesByVodId(vodIdStr);
    _downloadedEpisodes = {for (var e in list) e['episode']!: e['localPath']!};
    appLog('本地已下载集数: $_downloadedEpisodes');
  }

  Future<void> _fetchFavoriteStatus() async {
    final vodId = int.tryParse(_videoDetail?['vod_id']?.toString() ?? '') ?? 0;
    if (vodId > 0) {
      final favorited = await _apiManager.isVideoFavorited(vodId);
      if (!mounted) return;
      setState(() {
        _isFavorited = favorited;
      });
    }
  }

  Future<void> _fetchLikeStatus() async {
    final vodId = int.tryParse(_videoDetail?['vod_id']?.toString() ?? '') ?? 0;
    if (vodId <= 0) return;
    try {
      final liked = await MobileApi.instance.isLiked(vodId, mid: widget.mid);
      if (!mounted) return;
      setState(() => _isLiked = liked);
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    final vodId = int.tryParse(_videoDetail?['vod_id']?.toString() ?? '') ?? 0;
    if (vodId == 0) return;
    bool success = false;
    if (_isFavorited) {
      success = await _apiManager.removeVideoFavorite(vodId);
    } else {
      success = await _apiManager.addVideoFavorite(vodId);
    }
    if (success) {
      setState(() {
        _isFavorited = !_isFavorited;
      });
    }
  }

  Future<void> _toggleLike() async {
    final vodId = int.tryParse(_videoDetail?['vod_id']?.toString() ?? '') ?? 0;
    if (vodId <= 0) return;
    final next = !_isLiked;
    setState(() => _isLiked = next);
    try {
      await MobileApi.instance.toggleLike(
        vodId: vodId,
        like: next,
        mid: widget.mid,
      );
    } catch (_) {
      if (mounted) setState(() => _isLiked = !next);
    }
  }

  void _initBatteryAndTime() {
    _updateBatteryAndTime();
    _batteryTimer = Timer.periodic(
      Duration(seconds: 20),
      (_) => _updateBatteryAndTime(),
    );
  }

  Future<void> _updateBatteryAndTime() async {
    final now = DateTime.now();
    if (isDesktopPlatform) {
      if (mounted) setState(() => _currentTime = _formatTime(now));
      return;
    }
    try {
      final level = await _battery.batteryLevel;
      final state = await _battery.batteryState;
      if (!mounted) return;
      setState(() {
        _batteryLevel = level;
        _batteryState = state;
        _currentTime = _formatTime(now);
      });
    } catch (e) {
      if (mounted) setState(() => _currentTime = _formatTime(now));
    }
  }

  String _formatTime(DateTime dt) {
    String hour = dt.hour.toString().padLeft(2, '0');
    String minute = dt.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  void _initVolumeController() {
    _volumeController = VolumeController.instance;
    _volumeSubscription = _volumeController.addListener((volume) {
      setState(() {
        _volumeValue = volume;
      });
    }, fetchInitialVolume: true);
  }

  Future<void> _initBrightness() async {
    try {
      _brightnessValue = await ScreenBrightness().current;
    } catch (e) {
      appLog('获取亮度失败: $e');
    }
  }

  Future<void> _setBrightness(double value) async {
    value = value.clamp(0.0, 1.0);
    try {
      await ScreenBrightness().setScreenBrightness(value);
      setState(() {
        _brightnessValue = value;
        _brightnessIndicator = true;
      });
      _brightnessTimer?.cancel();
      _brightnessTimer = Timer(const Duration(milliseconds: 800), () {
        if (mounted) {
          setState(() {
            _brightnessIndicator = false;
          });
        }
      });
    } catch (e) {
      appLog('设置亮度失败: $e');
    }
  }

  Future<void> _setVolume(double value) async {
    value = value.clamp(0.0, 1.0);
    try {
      await _volumeController.setVolume(value);
      setState(() {
        _volumeValue = value;
        _volumeIndicator = true;
      });
      _volumeTimer?.cancel();
      _volumeTimer = Timer(const Duration(milliseconds: 800), () {
        if (mounted) {
          setState(() {
            _volumeIndicator = false;
          });
        }
      });
    } catch (e) {
      appLog('设置音量失败: $e');
    }
  }

  /// 启动进度条更新定时器
  void _startProgressUpdateTimer() {
    appLog('进入_startProgressUpdateTimer');
    _progressUpdateTimer?.cancel();
    _progressUpdateTimer = Timer.periodic(Duration(milliseconds: 200), (timer) {
      if (!mounted ||
          _videoPlayerController == null ||
          !_videoPlayerController!.value.isInitialized) {
        return;
      }

      if (_isDraggingProgress) return;

      _updateVideoProgress();
    });
  }

  void _updateVideoProgress() {
    if (_videoPlayerController == null ||
        !_videoPlayerController!.value.isInitialized) {
      return;
    }

    final position = _videoPlayerController!.value.position;
    final Duration duration = _videoPlayerController!.value.duration;

    // 检查视频是否真正加载完成（通过检查总时长是否大于0）
    bool isVideoLoaded = duration.inMilliseconds > 0;

    // 检查视频是否真正开始播放（确保视频已加载且开始播放）
    if (!_videoStarted &&
        isVideoLoaded &&
        position.inMilliseconds > 0 &&
        _videoPlayerController!.value.isPlaying) {
      appLog('视频开始播放，设置 _videoStarted = true');
      _videoStarted = true;

      // 清空之前可能已经发送的弹幕状态
      for (var item in _danmakuItems) {
        item['sent'] = false;
      }

      // 清空弹幕屏幕
      if (_danmakuController != null) {
        appLog('清空弹幕屏幕');
        _danmakuController!.clear();
      }

      // 确保弹幕控制器处于运行状态
      if (_danmakuController != null) {
        appLog('恢复弹幕控制器运行');
        _danmakuController!.resume();
        _danmakuRunning = true;
      }
    }

    if (isVideoLoaded) {
      final double progress = position.inMilliseconds / duration.inMilliseconds;
      if (mounted && progress != _videoProgress) {
        setState(() {
          _videoProgress = progress.clamp(0.0, 1.0);
          _currentVideoPosition = position.inMilliseconds;
        });
      }

      // ====== 新增：5/8时提前解析下一集 ======
      if (_playUrlsList.isNotEmpty &&
          _currentPlayFromIndex < _playUrlsList.length) {
        final nextIndex = _currentEpisodeIndex + 1;
        if (nextIndex < _playUrlsList[_currentPlayFromIndex].length) {
          final nextRawUrl =
              _playUrlsList[_currentPlayFromIndex][nextIndex]['url'] ?? '';
          // 只在5/8时且未提前解析过才触发
          if (_preResolvedNextIndex != nextIndex &&
              progress >= 5 / 8 &&
              nextRawUrl.isNotEmpty) {
            _preResolvedNextIndex = nextIndex;
            _preResolvedNextUrl = null;
            _preResolvedNextRawUrl = nextRawUrl;
            _preResolvedNextHeaders = const <String, String>{};
            _resolvePlayUrl(nextRawUrl, _playFromList[_currentPlayFromIndex])
                .then((result) {
                  if (mounted && _preResolvedNextIndex == nextIndex) {
                    _preResolvedNextUrl = result['url'] as String?;
                    _preResolvedNextRawUrl =
                        (result['rawUrl'] ?? nextRawUrl) as String?;
                    final parsedHeaders = result['headers'];
                    if (parsedHeaders is Map<String, String>) {
                      _preResolvedNextHeaders = parsedHeaders;
                    }
                  }
                })
                .catchError((e) {
                  // 解析失败不影响主流程
                  appLog('提前解析下一集失败: $e');
                });
          }
        }
      }
      // ====== END ======

      // 同步弹幕控制器状态
      _syncDanmakuControllerState();

      // 处理弹幕显示
      _handleDanmakuDisplay(position);
    }
  }

  /// 彻底释放所有播放器资源
  Future<void> _disposeAllPlayers() async {
    // 防止重复释放
    if (_isDisposingResources) return;
    _isDisposingResources = true;

    appLog('释放所有播放器资源');

    try {
      // 停止所有定时器
      _progressUpdateTimer?.cancel();
      _danmakuTimer?.cancel();
      _controlsTimer?.cancel();

      // 移除监听器 - 必须在dispose之前
      _videoPlayerController?.removeListener(_onVideoPositionChanged);

      // 暂停播放
      if (_videoPlayerController != null &&
          _videoPlayerController!.value.isInitialized) {
        try {
          await _videoPlayerController!.pause();
        } catch (e) {
          appLog('暂停播放失败: $e');
        }
      }

      // 释放 media_kit 播放器。打开失败时先 stop 再延迟销毁，避免旧版
      // media_kit 在 Android 主线程同步等待内核退出导致 ANR。
      if (_videoPlayerController != null) {
        final controller = _videoPlayerController!;
        try {
          await controller.disposeSafely();
        } catch (e) {
          appLog('释放 MediaKit 播放器失败: $e');
        } finally {
          _videoPlayerController = null;
        }
      }

      // 强制垃圾回收
      await Future.delayed(Duration(milliseconds: 300));
    } catch (e) {
      appLog('释放播放器资源时发生异常: $e');
    } finally {
      _isDisposingResources = false;
    }
  }

  @override
  void dispose() {
    appLog("VideoDetailPage dispose called");
    _pipStateSubscription?.cancel();
    if (_isInPip) unawaited(MediaControlService.exitPictureInPicture());
    // 取消所有定时器
    _controlsTimer?.cancel();
    _danmakuTimer?.cancel();
    _progressUpdateTimer?.cancel();

    // 新增：保存观看历史
    _saveWatchHistory();

    // 释放播放器资源
    _disposeAllPlayers();

    // 释放其他资源
    _animationController.dispose();
    _episodeScrollController.dispose();
    _mainScrollController.dispose();

    // 禁用屏幕常亮（桌面端无此能力）
    if (!isDesktopPlatform) WakelockPlus.disable();

    // 恢复系统UI设置
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);

    // TV 始终保持横屏；移动端退出全屏后恢复竖屏。
    if (_isFullScreen) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }

    // 移除错误的 disable 调用
    // _floating.disable().catchError((e) => appLog('退出PiP失败: $e'));

    _volumeSubscription?.cancel();
    _speedTipAnimController?.dispose();
    _pageController.dispose();
    _commentInputController.dispose();
    _danmakuInputController.dispose();
    _reviewController.dispose();
    _reviewFocusNode.dispose();
    _batteryTimer?.cancel();
    _watchingTimer?.cancel();
    super.dispose();
  }

  // 新增：保存观看历史方法
  void _saveWatchHistory() {
    try {
      if (_videoDetail != null &&
          _videoPlayerController != null &&
          _videoPlayerController!.value.isInitialized) {
        final String videoId = (_videoDetail?['vod_id'] ?? '').toString();
        final int episodeIndex = _currentEpisodeIndex;
        final int positionSeconds =
            _videoPlayerController!.value.position.inSeconds;
        final String playFrom =
            (_playFromList.isNotEmpty &&
                _currentPlayFromIndex < _playFromList.length)
            ? _playFromList[_currentPlayFromIndex]
            : '';
        final String videoTitle = (_videoDetail?['vod_name'] ?? '').toString();
        final String videoCover = (_videoDetail?['vod_pic'] ?? '').toString();
        final item = WatchHistoryItem(
          mid: widget.mid,
          videoId: videoId,
          episodeIndex: episodeIndex,
          positionSeconds: positionSeconds,
          durationSeconds: _videoPlayerController!.value.duration.inSeconds,
          playFrom: playFrom,
          timestamp: DateTime.now(),
          videoTitle: videoTitle,
          videoCover: videoCover,
        );
        unawaited(UserStore().addWatchHistory(item));
      }
    } catch (e) {
      appLog('保存观看历史失败: $e');
    }
  }

  /// 获取视频详情
  Future<void> _fetchVideoDetail() async {
    if (!mounted) return;

    try {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });

      // 获取视频详情数据
      final dynamic result = await MobileApi.instance
          .fetchDetail(widget.vodId)
          .then((detail) => detail.raw);

      if (!mounted) return;

      if (result is Map<String, dynamic>) {
        setState(() {
          _videoDetail = result;
          _isLoading = false;
        });
        // 优先请求收藏状态，保证按钮尽早显示
        _fetchFavoriteStatus();
        // 新增：详情获取后主动请求一次正在观看人数
        _fetchWatchingCount();

        // 相关推荐改为滚动到详情底部时再加载
        // 延后解析播放源/选集并自动播放，让详情首帧先渲染，降低进页ANR风险
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Future<void>.delayed(const Duration(milliseconds: 120), () {
            if (!mounted) return;
            _parsePlaySources();
            _parsePlayerList();

            // 支持初始集数/播放源/进度跳转
            int playFromIndex = 0;
            int episodeIndex = 0;
            if (_initPlayFrom != null && _playFromList.isNotEmpty) {
              final idx = _playFromList.indexOf(_initPlayFrom!);
              if (idx != -1) playFromIndex = idx;
            }
            if (_initEpisodeIndex != null) {
              episodeIndex = _initEpisodeIndex!;
            }
            // 历史记录里的集数可能超出当前视频实际集数，越界会抛出 RangeError
            // 并让整个详情页在 release 模式下灰屏，这里做一次钳制。
            if (playFromIndex < 0 || playFromIndex >= _playUrlsList.length) {
              playFromIndex = 0;
            }
            final episodesForSource = _playUrlsList.isNotEmpty
                ? _playUrlsList[playFromIndex]
                : <Map<String, String>>[];
            if (episodeIndex < 0 || episodeIndex >= episodesForSource.length) {
              episodeIndex = 0;
            }
            if (_playFromList.isNotEmpty && episodesForSource.isNotEmpty) {
              setState(() {
                _currentPlayFromIndex = playFromIndex;
                _currentEpisodeIndex = episodeIndex;
              });
            }
            // 进入详情页自动播放（不需要点击封面）——再延后一小段，避免与首帧争抢
            if (!_autoStartedPlayback &&
                _playFromList.isNotEmpty &&
                _playUrlsList.isNotEmpty) {
              _autoStartedPlayback = true;
              Future<void>.delayed(const Duration(milliseconds: 700), () {
                if (mounted &&
                    !_isPlayerInitializing &&
                    _videoPlayerController == null) {
                  _startPlayback();
                }
              });
            }
          });
        });

        // 评论改为进入评论页时再加载，避免进详情页就请求
      } else {
        if (mounted) {
          setState(() {
            _errorMessage = '获取视频详情失败: 数据格式错误';
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      appLog('获取视频详情失败: $e');
      if (mounted) {
        setState(() {
          _errorMessage = '获取视频详情失败: ${e.toString()}';
          _isLoading = false;
        });
      }
    }
  }

  /// 解析播放源和播放地址
  void _parsePlaySources() {
    if (_videoDetail == null || !mounted) return;

    // 解析播放源
    final String playFrom = (_videoDetail!['vod_play_from'] ?? '').toString();
    if (playFrom.isNotEmpty) {
      _playFromList = playFrom.split('\$\$\$');
    }

    // 解析播放地址
    final String playUrl = (_videoDetail!['vod_play_url'] ?? '').toString();
    if (playUrl.isNotEmpty) {
      // 分割不同播放源的地址
      final List<String> playUrlsBySource = playUrl.split('\$\$\$');

      _playUrlsList = [];
      _maxEpisodes = 0; // Reset max episodes

      // 处理每个播放源的地址
      for (var i = 0; i < playUrlsBySource.length; i++) {
        final String sourceUrl = playUrlsBySource[i];
        final List<Map<String, String>> episodes = [];

        // 分割每一集
        final List<String> episodeItems = sourceUrl.split('#');

        for (var episodeItem in episodeItems) {
          // 分割集数名称和URL
          final List<String> parts = episodeItem.split('\$');
          if (parts.length == 2) {
            episodes.add({
              'name': parts[0],
              'url': parts[1].replaceAll(r'\/', '/'),
            });
          }
        }
        _playUrlsList.add(episodes);
        // Update max episodes count
        if (episodes.length > _maxEpisodes) {
          _maxEpisodes = episodes.length;
        }
      }
    }

    appLog('播放源数量: ${_playFromList.length}, 最大集数: $_maxEpisodes');
  }

  /// 解析player_list
  void _parsePlayerList() {
    final playerList = _videoDetail?['player_list'];
    if (playerList is List) {
      for (var item in playerList) {
        if (item is Map<String, dynamic> && item['player'] != null) {
          _playerMap[item['player']] = item;
        }
      }
    }
  }

  /// 只接受 http/https；其它协议由播放器自行处理。
  bool _isHttpUrl(String url) {
    final uri = Uri.tryParse(url.trim().replaceAll(r'\/', '/'));
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  /// 按扩展名判断媒体直链，覆盖主流视频/流媒体格式。
  bool _isDirectMediaUrl(String url) {
    if (!_isHttpUrl(url)) return false;
    final path = url.split('?').first.split('#').first.toLowerCase();
    return _mediaFileExtensions.any(path.endsWith);
  }

  bool _isPlayableHttpResponse(http.Response response) {
    final status = response.statusCode;
    if (status < 200 || status >= 400) return false;
    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    if (contentType.startsWith('video/') || contentType.startsWith('audio/')) {
      return true;
    }
    if (contentType.contains('mpegurl') ||
        contentType.contains('dash+xml') ||
        contentType.contains('octet-stream') ||
        contentType.contains('binary') ||
        contentType.contains('mp4') ||
        contentType.contains('x-mpeg')) {
      return true;
    }
    // 部分 CDN 把 m3u8 当 text/plain 返回。
    if (contentType.startsWith('text/plain') &&
        response.body.trimLeft().startsWith('#EXTM3U')) {
      return true;
    }
    return false;
  }

  /// 从分享页 HTML 中提取真实媒体地址，不调用任何解析接口。
  List<String> _extractEmbeddedMediaUrls(String html, String baseUrl) {
    final text = html
        .replaceAll(r'\/', '/')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
    final found = <String>[];
    void addCandidate(String raw) {
      final value = raw.trim();
      if (value.isEmpty) return;
      Uri resolved;
      try {
        final base = Uri.parse(baseUrl);
        resolved = value.startsWith('http')
            ? Uri.parse(value)
            : base.resolve(value);
      } catch (_) {
        return;
      }
      final url = resolved.toString();
      if (_isHttpUrl(url) && !found.contains(url)) found.add(url);
    }

    // 常见 CMS/网盘分享页变量：var main = "/xxx/index.m3u8?sign=..."
    final named = RegExp(
      r'''(?:var\s+)?(?:main|m3u8|video(?:_url|_src)?|playurl|play_url|url)\s*[:=]\s*["']([^"']+)["']''',
      caseSensitive: false,
    );
    for (final m in named.allMatches(text)) {
      addCandidate(m.group(1) ?? '');
    }
    // 引号内带常见媒体扩展名的地址。
    final quoted = RegExp(
      r'''["']([^"']*\.(?:m3u8|mp4|m4v|mov|mkv|webm|flv|f4v|avi|wmv|mpg|mpeg|ts|m2ts|3gp|ogv|mpd)(?:\?[^"']*)?)["']''',
      caseSensitive: false,
    );
    for (final m in quoted.allMatches(text)) {
      addCandidate(m.group(1) ?? '');
    }
    // 裸链接兜底。
    final bare = RegExp(
      r'''https?://[^\s<>"']+\.(?:m3u8|mp4|m4v|mov|mkv|webm|flv|f4v|avi|wmv|mpg|mpeg|ts|m2ts|3gp|ogv|mpd)(?:\?[^\s<>"']*)?''',
      caseSensitive: false,
    );
    for (final m in bare.allMatches(text)) {
      addCandidate(m.group(0) ?? '');
    }
    return found;
  }

  /// 根据player_list自动处理url。
  ///
  /// 播放地址必须先确认是媒体再交给 media_kit，否则 libmpv 会把 HTML/JSON
  /// 当成媒体打开并抛出 "Failed to recognize file format."。
  Future<Map<String, dynamic>> _resolvePlayUrl(
    String rawUrl,
    String playFrom,
  ) async {
    const defaultUa =
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:138.0) Gecko/20100101 Firefox/138.0';
    final normalized = rawUrl.trim().replaceAll(r'\/', '/');
    final playerInfo = _playerMap[playFrom];
    final referer = (playerInfo?['referer'] ?? '').toString();
    final headers = <String, String>{
      if (referer.isNotEmpty) 'Referer': referer,
    };
    final parseApi = (playerInfo?['url'] ?? '').toString();
    // 后端只有在播放器配置了 parse 且 ps=1 时才下发 type=json / url。
    // 没有这两个字段的播放源一律视为直连，绝不请求任何解析接口。
    final needsParse =
        playerInfo != null &&
        playerInfo['type']?.toString() == 'json' &&
        parseApi.isNotEmpty;

    Future<http.Response?> probe(String candidate) async {
      if (candidate.isEmpty) return null;
      final value = candidate.trim().replaceAll(' ', '%20');
      final lower = value.toLowerCase();
      if (lower.contains('player-code-') || lower.startsWith('section:')) {
        return null;
      }
      final uri = Uri.tryParse(value);
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        return null;
      }
      try {
        return await http
            .get(
              uri,
              headers: <String, String>{
                ...headers,
                'User-Agent': defaultUa,
                'Range': 'bytes=0-0',
              },
            )
            .timeout(const Duration(seconds: 8));
      } catch (e) {
        appLog('校验播放地址可用性失败: $e');
        return null;
      }
    }

    /// Range 探测可能只返回 1 字节，提取页面内媒体地址时必须重新取完整正文。
    Future<String> fetchFullBody(String candidate) async {
      final uri = Uri.tryParse(candidate.trim().replaceAll(' ', '%20'));
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        return '';
      }
      try {
        final response = await http
            .get(
              uri,
              headers: <String, String>{...headers, 'User-Agent': defaultUa},
            )
            .timeout(const Duration(seconds: 8));
        return response.body;
      } catch (e) {
        appLog('读取分享页正文失败: $e');
        return '';
      }
    }

    /// 返回真正可播的地址；分享页会从 HTML 中提取真实媒体地址。
    Future<String?> tryCandidate(
      String candidate, {
      String? htmlBaseUrl,
    }) async {
      if (_isDirectMediaUrl(candidate)) return candidate;
      final response = await probe(candidate);
      if (response == null) return null;
      if (_isPlayableHttpResponse(response)) return candidate;
      final contentType = (response.headers['content-type'] ?? '')
          .toLowerCase();
      if (!contentType.contains('html') && !contentType.contains('json')) {
        return null;
      }
      final body = contentType.contains('html') || contentType.contains('json')
          ? await fetchFullBody(candidate)
          : response.body;
      for (final embedded in _extractEmbeddedMediaUrls(
        body,
        htmlBaseUrl ?? candidate,
      )) {
        final embeddedResponse = await probe(embedded);
        if (embeddedResponse != null &&
            _isPlayableHttpResponse(embeddedResponse)) {
          appLog('从页面中提取真实媒体地址: $embedded');
          return embedded;
        }
      }
      return null;
    }

    if (_isDirectMediaUrl(normalized)) {
      return {'url': normalized, 'headers': headers, 'rawUrl': normalized};
    }

    // 未配置解析接口的播放源一律直连。很多 CDN 直链不带扩展名，不能因为
    // 扩展名判断失败就去请求解析接口；分享页则尝试提取页面内真实媒体地址。
    if (!needsParse) {
      final playable = await tryCandidate(normalized);
      if (playable != null) {
        appLog('直连播放（播放器未配置解析接口）: $playable');
        return {'url': playable, 'headers': headers, 'rawUrl': normalized};
      }
      throw Exception('解析失败');
    }

    // 需要解析/嗅探时，优先走统一解析逻辑（支持后端解析、嗅探模式、WebView嗅探）
    try {
      final sniffed = await resolveWithSniff(
        context,
        api: MobileApi.instance,
        rawUrl: normalized,
        customParseUrl: parseApi.isNotEmpty ? parseApi : null,
        needsParse: true,
        from: playFrom,
      );
      if (sniffed != null && sniffed.isNotEmpty) {
        final playable = await tryCandidate(sniffed) ?? sniffed;
        return {'url': playable, 'headers': headers, 'rawUrl': normalized};
      }
    } catch (_) {
      // fallback to legacy logic below
    }

    // 只有播放器明确配置了 JSON 解析接口时，才请求该接口。
    final apiUrl = parseApi + Uri.encodeComponent(normalized);
    appLog('解析URL: $apiUrl');
    try {
      final resp = await http
          .get(Uri.parse(apiUrl), headers: {'User-Agent': defaultUa})
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        final resolved = (data is Map ? data['url'] : null)?.toString() ?? '';
        final playable = resolved.isEmpty ? null : await tryCandidate(resolved);
        if (playable != null) {
          appLog('解析成功，真实URL: $playable');
          return {'url': playable, 'headers': headers, 'rawUrl': normalized};
        }
        appLog('JSON解析结果不是可播放媒体: $resolved');
      } else {
        appLog('HTTP请求失败: ${resp.statusCode}');
      }
    } catch (e) {
      appLog('JSON解析异常: $e');
    }

    // 解析接口失败时仍走后端 /v1/parse，但仅限“需要解析”的播放源。
    try {
      final parsed = await _apiManager.get(
        '/v1/parse',
        queryParameters: {'url': normalized},
      );
      final resolved = (parsed is Map ? parsed['url'] : null)?.toString() ?? '';
      final playable = resolved.isEmpty ? null : await tryCandidate(resolved);
      if (playable != null) {
        return {'url': playable, 'headers': headers, 'rawUrl': normalized};
      }
    } catch (e) {
      appLog('后端解析播放地址失败: $e');
    }

    throw Exception('解析失败');
  }

  /// 只拦截明显的 HTML 播放页；真正的媒体校验在 [_resolvePlayUrl] 完成。
  bool _isHtmlPage(String url) {
    if (_isDirectMediaUrl(url)) return false;
    final lower = url.toLowerCase().split('?').first;
    return lower.endsWith('.html') || lower.contains('/play/');
  }

  /// 普通探测失败时，按扩展名给出 libavformat demuxer 名称作为兜底。
  /// 无扩展名的 CDN 直链返回 null，依靠 libmpv 降低探测分数处理。
  String? _guessLavfFormat(String url) {
    final path = url.toLowerCase().split('?').first.split('#').first;
    if (path.endsWith('.m3u8')) return 'hls';
    if (path.endsWith('.mpd')) return 'dash';
    if (path.endsWith('.ts') ||
        path.endsWith('.m2ts') ||
        path.endsWith('.mts')) {
      return 'mpegts';
    }
    if (path.endsWith('.flv') || path.endsWith('.f4v')) return 'flv';
    if (path.endsWith('.mp4') ||
        path.endsWith('.m4v') ||
        path.endsWith('.mov') ||
        path.endsWith('.3gp')) {
      return 'mp4';
    }
    if (path.endsWith('.mkv')) return 'matroska';
    if (path.endsWith('.webm')) return 'webm';
    if (path.endsWith('.avi')) return 'avi';
    if (path.endsWith('.wmv') || path.endsWith('.asf')) return 'asf';
    if (path.endsWith('.mpg') || path.endsWith('.mpeg')) return 'mpeg';
    if (path.endsWith('.ogv') || path.endsWith('.ogg')) return 'ogg';
    return null;
  }

  /// 构造播放器初始化候选地址。
  ///
  /// 源站拒绝 Referer/Cookie 或 URL 含未编码字符时，从“完整请求头”逐步
  /// 降级到“仅 UA”和“无请求头”，并在最后尝试后端返回的原始地址。
  List<Map<String, dynamic>> _buildPlayerCandidates(
    String url,
    Map<String, String>? headers, {
    String? rawUrl,
  }) {
    const defaultUa =
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:138.0) Gecko/20100101 Firefox/138.0';
    final originalHeaders = <String, String>{...?headers};
    if (!originalHeaders.containsKey('User-Agent')) {
      originalHeaders['User-Agent'] = defaultUa;
    }

    final sanitized = url.trim().replaceAll(' ', '%20');
    final uaOnly = <String, String>{'User-Agent': defaultUa};

    final candidates = <Map<String, dynamic>>[
      {'url': url, 'headers': originalHeaders},
      {'url': sanitized, 'headers': originalHeaders},
      {'url': sanitized, 'headers': uaOnly},
      {'url': sanitized, 'headers': <String, String>{}},
    ];

    if (rawUrl != null &&
        rawUrl.isNotEmpty &&
        rawUrl != url &&
        rawUrl != sanitized) {
      candidates
        ..add({'url': rawUrl, 'headers': originalHeaders})
        ..add({'url': rawUrl, 'headers': <String, String>{}});
    }

    // 去重，避免重复初始化同一个地址
    final seen = <String>{};
    return candidates.where((c) {
      final headerMap = c['headers'] as Map<String, String>;
      final headerKey =
          headerMap.entries.map((e) => '${e.key}=${e.value}').toList()..sort();
      final key = '${c['url']}|${headerKey.join(';')}';
      if (seen.contains(key)) return false;
      seen.add(key);
      return true;
    }).toList();
  }

  /// 播放过程中 media_kit 报表层错误时，降级为无请求头重试一次。
  void _handlePlaybackRuntimeError(String description) {
    // PiP 切换期间 surface 变化可能短暂报错，立即重建播放器会造成卡顿/黑屏。
    if (!mounted || _isInPip || _playerErrorRetryCount >= 2) return;
    _playerErrorRetryCount++;
    final url = _currentPlayUrl;
    if (url.isEmpty) return;
    appLog('播放运行时错误，降级重试($_playerErrorRetryCount): $description');
    _lastInitializedUrl = null;
    _initializePlayer(
      url,
      rawUrl: _currentRawUrl,
      headers: _currentHeaders,
      customSeekSeconds: _videoPlayerController?.value.position.inSeconds ?? 0,
    );
  }

  void _showSourceSwitchSheet() {
    if (_playFromList.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('暂无可用线路')));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E212B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '切换线路',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF111827),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: List.generate(_playFromList.length, (i) {
                    final selected = i == _currentPlayFromIndex;
                    final name = _playFromList[i].toString();
                    return ChoiceChip(
                      label: Text(name),
                      selected: selected,
                      onSelected: (_) {
                        Navigator.of(ctx).pop();
                        _switchPlaySource(i);
                      },
                    );
                  }),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _switchPlaySource(int index) async {
    if (index < 0 || index >= _playFromList.length) return;
    if (index == _currentPlayFromIndex) return;
    final episodes = (index < _playUrlsList.length)
        ? _playUrlsList[index]
        : const <Map<String, String>>[];
    if (episodes.isEmpty) return;
    final nextEpisode = _currentEpisodeIndex.clamp(0, episodes.length - 1);
    final rawUrl = episodes[nextEpisode]['url'] ?? '';
    if (rawUrl.isEmpty) return;

    setState(() {
      _currentPlayFromIndex = index;
      _currentEpisodeIndex = nextEpisode;
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await _resolvePlayUrl(rawUrl, _playFromList[index]);
      final realUrl = result['url'] as String;
      final headers = (result['headers'] as Map<String, String>?) ?? {};
      await _initializePlayer(
        realUrl,
        rawUrl: result['rawUrl'] ?? rawUrl,
        episodeIndex: nextEpisode,
        playFromIndex: index,
        headers: headers,
      );
    } catch (e) {
      appLog('切换线路失败: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = '切换线路失败';
        });
      }
    }
  }

  /// 用户主动点击播放时调用：解析当前选中集数并初始化播放器。
  Future<void> _startPlayback() async {
    if (_isPlayerInitializing) return;
    if (_videoPlayerController != null &&
        _videoPlayerController!.value.isInitialized) {
      _togglePlay();
      return;
    }
    if (_playFromList.isEmpty || _playUrlsList.isEmpty) return;
    final playFromIndex = _currentPlayFromIndex.clamp(
      0,
      _playFromList.length - 1,
    );
    final episodes = _playUrlsList[playFromIndex];
    if (episodes.isEmpty) return;
    final episodeIndex = _currentEpisodeIndex.clamp(0, episodes.length - 1);
    final rawUrl = episodes[episodeIndex]['url'] ?? '';
    if (rawUrl.isEmpty) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final result = await _resolvePlayUrl(
        rawUrl,
        _playFromList[playFromIndex],
      );
      final realUrl = result['url'] as String;
      final headers = (result['headers'] as Map<String, String>?) ?? {};
      await _initializePlayer(
        realUrl,
        rawUrl: result['rawUrl'] ?? rawUrl,
        episodeIndex: episodeIndex,
        playFromIndex: playFromIndex,
        headers: headers,
      );
    } catch (e) {
      appLog('启动播放失败: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = '播放地址解析失败';
        });
      }
    }
  }

  /// 初始化播放器
  Future<void> _initializePlayer(
    String url, {
    String? rawUrl,
    int? episodeIndex,
    int? playFromIndex,
    int? customSeekSeconds,
    Map<String, String>? headers,
  }) async {
    // 防止重复初始化同一个URL；出错后的“重试”必须允许再次初始化同一地址
    if (_isPlayerInitializing ||
        (url == _lastInitializedUrl && _errorMessage == null)) {
      appLog('播放器正在初始化或URL未改变，跳过');
      return;
    }

    // 如果当前有正在进行的初始化，等待它完成
    if (_playerInitializationCompleter != null &&
        !_playerInitializationCompleter!.isCompleted) {
      appLog('等待上一个播放器初始化完成...');
      await _playerInitializationCompleter!.future;
    }

    // 切换视频/播放源时重置运行时重试计数；同一地址的降级重试不重置。
    if (url != _currentPlayUrl) {
      _playerErrorRetryCount = 0;
    }

    // 创建新的Completer
    _playerInitializationCompleter = Completer<bool>();

    if (!mounted) {
      _playerInitializationCompleter!.complete(false);
      return;
    }

    setState(() {
      _isPlayerInitializing = true;
      _isLoading = true;
      _errorMessage = null;
      _currentPlayUrl = url;
      _lastInitializedUrl = url;
      _currentRawUrl = rawUrl ?? url;
      _currentHeaders = headers ?? const <String, String>{};
    });

    // 已投屏时换集/换线路自动把新地址推送给同一台设备。
    final castDevice = _activeCastDevice;
    if (castDevice != null && url != _lastCastUrl) {
      unawaited(_castToDevice(castDevice, showMessage: false));
    }

    // 释放旧的播放器资源
    await _disposeAllPlayers();

    appLog('开始初始化播放器: $url');

    try {
      // 检查是否为HTML页面
      if (_isHtmlPage(url)) {
        throw Exception('URL是HTML页面，无法直接播放');
      }

      // 播放内核使用 media_kit。源站拒绝 Referer/Cookie 或 URL 含未编码字符
      // 时，依次尝试多种候选组合，任一成功即可播放，避免直接黑屏。
      final candidates = _buildPlayerCandidates(url, headers, rawUrl: rawUrl);
      Object? lastError;
      MediaKitVideoController? selectedController;

      Future<MediaKitVideoController?> tryCandidate(
        String candidateUrl,
        Map<String, String> candidateHeaders, {
        String? forcedFormat,
      }) async {
        if (_isHtmlPage(candidateUrl)) {
          lastError = Exception('URL是HTML页面，无法直接播放');
          return null;
        }
        final formatHint = forcedFormat == null ? '' : '，强制格式 $forcedFormat';
        appLog('初始化播放器url: $candidateUrl$formatHint');
        appLog('初始化播放器headers: $candidateHeaders');
        final controller = MediaKitVideoController(tvMode: false);
        try {
          await controller.open(
            candidateUrl,
            headers: candidateHeaders,
            forcedFormat: forcedFormat,
          );
          if (!mounted) {
            await controller.disposeSafely();
            _playerInitializationCompleter!.complete(false);
            return null;
          }
          return controller;
        } catch (e) {
          appLog('播放器候选地址初始化失败: $e');
          lastError = e;
          await controller.disposeSafely();
          return null;
        }
      }

      String? selectedUrl;
      Map<String, String>? selectedHeaders;

      // 第一轮：降低 libmpv 探测分数后按请求头组合逐个尝试。
      for (final candidate in candidates) {
        final candidateUrl = candidate['url'] as String;
        final candidateHeaders = Map<String, String>.from(
          candidate['headers'] as Map<String, String>,
        );
        final controller = await tryCandidate(candidateUrl, candidateHeaders);
        if (!mounted) return;
        if (controller != null) {
          selectedController = controller;
          selectedUrl = candidateUrl;
          selectedHeaders = candidateHeaders;
          lastError = null;
          break;
        }
      }

      // 第二轮：仅在明确知道封装格式时强制 demuxer。无扩展名的 CDN 直链
      // 不做猜测，避免把正常 MP4/HLS 强制成错误格式。
      if (selectedController == null) {
        for (final candidate in candidates) {
          final candidateUrl = candidate['url'] as String;
          final forcedFormat = _guessLavfFormat(candidateUrl);
          if (forcedFormat == null) continue;
          final candidateHeaders = Map<String, String>.from(
            candidate['headers'] as Map<String, String>,
          );
          final controller = await tryCandidate(
            candidateUrl,
            candidateHeaders,
            forcedFormat: forcedFormat,
          );
          if (!mounted) return;
          if (controller != null) {
            selectedController = controller;
            selectedUrl = candidateUrl;
            selectedHeaders = candidateHeaders;
            lastError = null;
            break;
          }
        }
      }

      if (selectedController == null) {
        throw lastError ?? Exception('播放器初始化失败');
      }
      // 记录实际播放成功的地址/请求头，供一起看/投屏/重试复用，避免复用失败候选。
      if (selectedUrl != null && selectedUrl.isNotEmpty) {
        _currentPlayUrl = selectedUrl;
        _lastInitializedUrl = selectedUrl;
      }
      if (selectedHeaders != null) {
        _currentHeaders = selectedHeaders;
      }
      // 详情页解析成功后将直链临时缓存到 Redis，创建一起看房间时可直接复用。
      if (_currentPlayUrl.trim().isNotEmpty) {
        final cacheRaw = (rawUrl ?? _currentRawUrl ?? '').trim();
        final cacheEp = episodeIndex ?? _currentEpisodeIndex;
        final cacheSrc = playFromIndex ?? _currentPlayFromIndex;
        MobileApi.instance
            .setWatchResolvedPlayCache(
              vodId: widget.vodId,
              sourceIndex: cacheSrc,
              episodeIndex: cacheEp,
              rawUrl: cacheRaw,
              url: _currentPlayUrl,
            )
            .catchError((_) {});
      }
      selectedController.addListener(_onVideoPositionChanged);
      _videoPlayerController = selectedController;
      _videoAspectRatio = selectedController.value.aspectRatio;
      _videoFit = BoxFit.contain;
      appLog('播放器初始化成功');
      _startProgressUpdateTimer();

      if (!mounted) {
        _playerInitializationCompleter!.complete(false);
        return;
      }

      setState(() {
        _isPlayerInitializing = false;
        _isLoading = false;
        _isPlaying = true;
        _videoProgress = 0.0;
        _videoStarted = false;
        _danmakuRunning = false;
      });

      // 重置弹幕状态
      if (_danmakuController != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _danmakuController != null) {
            _danmakuController!.pause();
            _danmakuController!.clear();
          }
        });
      }
      _danmakuItems = [];

      // 获取弹幕数据（按视频 + 剧集从后台弹幕管理加载）
      _fetchDanmaku(
        widget.vodId,
        episodeIndex: episodeIndex ?? _currentEpisodeIndex,
      );

      // ========== 优化历史记录跳转体验 ==========
      int? targetSeconds;
      // 只在首次播放时用入口参数或历史
      if (_isFirstPlay) {
        if (_initPositionSeconds != null) {
          targetSeconds = _initPositionSeconds;
        } else {
          // 查本地历史（当前视频、当前集）
          final list = UserStore().watchHistory
              .where(
                (item) =>
                    item.videoId == (widget.vodId.toString()) &&
                    (episodeIndex != null
                        ? item.episodeIndex == episodeIndex
                        : true),
              )
              .toList();
          if (list.isNotEmpty) {
            targetSeconds = list.first.positionSeconds;
          } else {
            targetSeconds = 0;
          }
        }
        _isFirstPlay = false;
      } else if (customSeekSeconds != null) {
        targetSeconds = customSeekSeconds;
      } else if (episodeIndex != null) {
        // 切集时查找该集的历史
        final list = UserStore().watchHistory
            .where(
              (item) =>
                  item.videoId == (widget.vodId.toString()) &&
                  item.episodeIndex == episodeIndex,
            )
            .toList();
        if (list.isNotEmpty) {
          targetSeconds = list.first.positionSeconds;
        } else {
          targetSeconds = 0;
        }
      } else {
        targetSeconds = 0;
      }
      if (targetSeconds != null &&
          _videoPlayerController != null &&
          _videoPlayerController!.value.isInitialized) {
        await _videoPlayerController!.seekTo(Duration(seconds: targetSeconds));
      }
      await _videoPlayerController?.play();
      if (mounted) setState(() => _isPlaying = true);
      // ========== END ==========

      // 标记初始化成功
      _playerInitializationCompleter!.complete(true);
    } catch (e) {
      appLog('播放器初始化失败: $e');
      if (mounted) {
        setState(() {
          _errorMessage = '播放器初始化失败: ${e.toString()}';
          _isPlayerInitializing = false;
          _isLoading = false;
        });
      }
      // 标记初始化失败
      _playerInitializationCompleter!.complete(false);
    }
  }

  /// 视频位置变化监听
  void _onVideoPositionChanged() {
    if (!mounted ||
        _videoPlayerController == null ||
        !_videoPlayerController!.value.isInitialized) {
      return;
    }

    // ExoPlayer 的 Source error 可能在 initialize() 成功之后才异步回调，
    // 这里捕获并降级重试，避免停留在黑屏。
    if (_videoPlayerController!.value.hasError) {
      _handlePlaybackRuntimeError(
        _videoPlayerController!.value.errorDescription ?? '未知播放错误',
      );
      return;
    }

    // 片头/片尾跳过（按当前影片ID生效）
    _applyIntroSkipIfNeeded();
    _applyOutroSkipIfNeeded();

    // 定时关闭（播完当前视频）
    if (_sleepTimerMode == 'end') {
      final dur = _videoPlayerController!.value.duration;
      final pos = _videoPlayerController!.value.position;
      if (dur.inSeconds > 0 &&
          pos.inSeconds > 0 &&
          (dur - pos).inSeconds <= 1) {
        _videoPlayerController?.pause();
        if (mounted) {
          setState(() {
            _isPlaying = false;
            _cancelSleepTimer();
          });
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('定时关闭：视频已结束')));
        }
        return;
      }
    }

    // media_kit 的视频参数可能在 open() 之后才更新，自动模式下同步画面比例。
    if (_aspectRatioMode == AspectRatioMode.auto) {
      final ratio = _videoPlayerController!.value.aspectRatio;
      if (ratio > 0 && (ratio - _videoAspectRatio).abs() > 0.01) {
        _videoAspectRatio = ratio;
      }
    }

    final bool isPlaying = _videoPlayerController!.value.isPlaying;
    final bool isVideoLoaded =
        _videoPlayerController!.value.duration.inMilliseconds > 0;

    // 检测播放状态变化
    if (isPlaying != _isPlaying) {
      appLog('视频播放状态变化: [32m${isPlaying ? "播放" : "暂停"}[0m');
      setState(() {
        _isPlaying = isPlaying;
      });

      // 如果暂停播放，重置弹幕发送状态，已完成
      if (!isPlaying) {
        appLog('视频暂停，暂停弹幕发送');
        _danmakuController?.pause();
        _danmakuRunning = false;
      } else if (isVideoLoaded) {
        appLog('视频播放，恢复弹幕发送');
        _danmakuController?.resume();
        _danmakuRunning = true;
      }
    }

    // ===== 自动切换下一集（无感切换） =====
    final position = _videoPlayerController!.value.position;
    final duration = _videoPlayerController!.value.duration;
    if (_autoPlayNextEpisode &&
        !_isSwitchingEpisode &&
        duration.inMilliseconds > 0 &&
        (position.inMilliseconds >= duration.inMilliseconds - 500) && // 容差0.5秒
        _currentPlayFromIndex < _playUrlsList.length &&
        _currentEpisodeIndex + 1 <
            _playUrlsList[_currentPlayFromIndex].length) {
      _switchEpisode(_currentEpisodeIndex + 1);
    }
    // ===== END =====
  }

  /// 切换播放源
  Future<void> _switchPlayFrom(int index) async {
    if (_isSwitchingPlayFrom ||
        index == _currentPlayFromIndex ||
        index >= _playFromList.length) {
      return;
    }

    setState(() {
      _isSwitchingPlayFrom = true;
      _currentPlayFromIndex = index;
      _currentEpisodeIndex = 0; // 切换播放源后默认从第一集开始
      _isLoading = true;
      _errorMessage = null;
    });

    // 清空弹幕
    _danmakuController?.clear();
    _danmakuItems = [];

    try {
      if (_playUrlsList.length > index && _playUrlsList[index].isNotEmpty) {
        final String url = _playUrlsList[index][0]['url'] ?? '';
        if (url.isNotEmpty) {
          try {
            // 尝试解析URL
            final result = await _resolvePlayUrl(url, _playFromList[index]);
            final realUrl = result['url'] as String;
            final headers = (result['headers'] as Map<String, String>?) ?? {};
            await _initializePlayer(
              realUrl,
              rawUrl: result['rawUrl'] ?? url,
              headers: headers,
              playFromIndex: index,
              episodeIndex: 0,
            );
          } catch (e) {
            appLog('初始化播放器失败: $e');
            if (mounted) {
              setState(() {
                _errorMessage = '播放地址解析失败';
                _isLoading = false;
              });
            }
          }
        }
      }
    } catch (e) {
      appLog('切换播放源失败: $e');
      if (mounted) {
        setState(() {
          _errorMessage = '切换播放源失败: ${e.toString()}';
          _isLoading = false;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSwitchingPlayFrom = false;
        });
      }
    }
  }

  /// 切换集数
  Future<void> _switchEpisode(int index) async {
    if (_isSwitchingEpisode ||
        _currentPlayFromIndex >= _playUrlsList.length ||
        index >= _playUrlsList[_currentPlayFromIndex].length ||
        index == _currentEpisodeIndex) {
      return;
    }
    final int token = ++_switchEpisodeToken;
    _isSwitchingEpisode = true;
    _danmakuController?.clear();
    _danmakuItems = [];
    try {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
      final String rawUrl =
          _playUrlsList[_currentPlayFromIndex][index]['url'] ?? '';
      final String episodeName =
          _playUrlsList[_currentPlayFromIndex][index]['name'] ?? '';
      // 优先本地
      String? localPath = _downloadedEpisodes[episodeName];
      if (localPath != null && localPath.isNotEmpty) {
        appLog('使用本地已下载: $localPath');
        await _initializePlayer(
          localPath,
          rawUrl: localPath,
          episodeIndex: index,
          playFromIndex: _currentPlayFromIndex,
        );
        setState(() {
          _currentEpisodeIndex = index;
          _isLoading = false;
        });
        return;
      }
      // ...原有网络逻辑...
      if (_preResolvedNextIndex == index &&
          _preResolvedNextUrl != null &&
          _preResolvedNextUrl!.isNotEmpty) {
        int? seekSeconds;
        final list = UserStore().watchHistory
            .where(
              (item) =>
                  item.videoId == (widget.vodId.toString()) &&
                  item.episodeIndex == index,
            )
            .toList();
        if (list.isNotEmpty) {
          seekSeconds = list.first.positionSeconds;
        }
        await _initializePlayer(
          _preResolvedNextUrl!,
          rawUrl: _preResolvedNextRawUrl ?? rawUrl,
          headers: _preResolvedNextHeaders,
          episodeIndex: index,
          playFromIndex: _currentPlayFromIndex,
          customSeekSeconds: seekSeconds,
        );
      } else if (rawUrl.isNotEmpty) {
        try {
          if (token != _switchEpisodeToken || !mounted) return;
          final result = await _resolvePlayUrl(
            rawUrl,
            _playFromList[_currentPlayFromIndex],
          );
          final realUrl = result['url'] as String;
          final headers = (result['headers'] as Map<String, String>?) ?? {};
          if (token != _switchEpisodeToken || !mounted) return;
          int? seekSeconds;
          final list = UserStore().watchHistory
              .where(
                (item) =>
                    item.videoId == (widget.vodId.toString()) &&
                    item.episodeIndex == index,
              )
              .toList();
          if (list.isNotEmpty) {
            seekSeconds = list.first.positionSeconds;
          }
          await _initializePlayer(
            realUrl,
            rawUrl: result['rawUrl'] ?? rawUrl,
            episodeIndex: index,
            playFromIndex: _currentPlayFromIndex,
            customSeekSeconds: seekSeconds,
            headers: headers,
          );
        } catch (e) {
          appLog('初始化播放器失败: $e');
          if (token != _switchEpisodeToken || !mounted) return;
          setState(() {
            _errorMessage = '播放地址解析失败';
          });
        }
      }
      if (_preResolvedNextIndex == index) {
        _preResolvedNextUrl = null;
        _preResolvedNextRawUrl = null;
        _preResolvedNextHeaders = const <String, String>{};
        _preResolvedNextIndex = null;
      }
      if (mounted && token == _switchEpisodeToken) {
        setState(() {
          _currentEpisodeIndex = index;
          _isLoading = false;
        });
        _saveWatchHistory();
      }
    } catch (e) {
      appLog('切换集数失败: $e');
      if (mounted && token == _switchEpisodeToken) {
        setState(() {
          _isLoading = false;
          _errorMessage = '切换集数失败: ${e.toString()}';
        });
      }
    } finally {
      if (token == _switchEpisodeToken) {
        _isSwitchingEpisode = false;
      }
    }
  }

  /// 获取评论
  Future<void> _fetchComments() async {
    if (!mounted) return;

    try {
      setState(() {
        _isLoadingComments = true;
        _commentErrorMessage = null;
      });

      // 调用API获取评论
      final page = await MobileApi.instance.fetchComments(widget.vodId);
      final dynamic result = {
        'list': page.items
            .map(
              (item) => <String, dynamic>{
                'comment_id': item.id,
                'comment_name': item.name,
                'comment_content': item.content,
                'comment_time': item.time,
                'comment_up': item.likes,
                'comment_score': item.score,
                'user_portrait': item.avatar,
                'user_id': item.userId,
              },
            )
            .toList(),
      };

      if (!mounted) return;

      if (result is Map<String, dynamic> &&
          result.containsKey('list') &&
          result['list'] is List) {
        setState(() {
          _commentList = result['list'] as List<dynamic>;
          _isLoadingComments = false;
        });
      } else {
        setState(() {
          _commentErrorMessage = '获取评论失败: 数据格式错误';
          _isLoadingComments = false;
        });
      }
    } catch (e) {
      appLog('获取评论列表异常: $e');
      if (mounted) {
        setState(() {
          _commentErrorMessage = '获取评论失败: ${e.toString()}';
          _isLoadingComments = false;
        });
      }
    }
  }

  /// 获取弹幕数据（对接后台「基础-弹幕管理」）
  Future<void> _fetchDanmaku(int vodId, {int episodeIndex = 0}) async {
    if (!_danmakuEnabled || !mounted) return;
    setState(() {
      _isLoadingDanmaku = true;
      _danmakuErrorMessage = null;
    });

    try {
      final result = await _apiManager.getDanmaku(
        vodId,
        episodeIndex: episodeIndex,
      );
      final rawList = result is Map
          ? (result['list'] ?? result['data'])
          : result;
      if (rawList is! List) throw Exception('弹幕数据格式错误');

      final parsedItems = <Map<String, dynamic>>[];
      for (final item in rawList) {
        if (item is! Map) continue;
        final content = (item['content'] ?? item['text'] ?? '').toString();
        if (content.isEmpty) continue;

        final double time = item['time'] is num
            ? (item['time'] as num).toDouble()
            : double.tryParse(item['time']?.toString() ?? '') ?? 0.0;
        final String position = (item['position'] ?? item['type'] ?? 'scroll')
            .toString();
        final DanmakuItemType type = position == 'bottom'
            ? DanmakuItemType.bottom
            : position == 'top'
            ? DanmakuItemType.top
            : DanmakuItemType.scroll;
        final colorStr = (item['color'] ?? '#FFFFFF').toString();

        parsedItems.add({
          'time': time,
          'type': type,
          'color': colorStr,
          'parsedColor': _convertDanmakuColor(colorStr),
          'text': content,
          'sent': false,
        });
      }

      if (!mounted) return;
      setState(() {
        _isLoadingDanmaku = false;
        _danmakuItems = parsedItems;
      });
    } catch (e) {
      appLog('获取弹幕失败: $e');
      if (mounted) {
        setState(() {
          _danmakuErrorMessage = '获取弹幕失败: ${e.toString()}';
          _isLoadingDanmaku = false;
        });
      }
    }
  }

  // 添加弹幕到控制器
  void _addDanmaku(
    String text,
    Color color, {
    DanmakuItemType type = DanmakuItemType.scroll,
  }) {
    if (_danmakuController == null || !mounted) return;

    try {
      _danmakuController!.addDanmaku(
        DanmakuContentItem(text, color: color, type: type),
      );
    } catch (e) {
      appLog('添加弹幕失败: $e');
    }
  }

  // 在视频播放位置变化时处理弹幕显示1
  void _handleDanmakuDisplay(Duration position) {
    if (!_danmakuEnabled ||
        _danmakuItems.isEmpty ||
        _danmakuController == null ||
        !_videoPlayerController!.value.isPlaying) {
      return;
    }

    final double currentTime = position.inMilliseconds / 1000.0;

    for (var item in _danmakuItems) {
      if (!(item['sent'] ?? false)) {
        final double itemTime = item['time'] as double;
        // 使用较小的容差范围，确保弹幕显示更精确
        final double tolerance = 0.3;

        if (itemTime <= currentTime + tolerance &&
            itemTime >= currentTime - tolerance) {
          _addDanmaku(
            item['text'],
            item['parsedColor'] ?? Colors.white,
            type: item['type'] ?? DanmakuItemType.scroll,
          );
          item['sent'] = true;
        }
      }
    }
  }

  // 解析弹幕颜色
  Color _convertDanmakuColor(String colorStr) {
    try {
      if (colorStr.startsWith('#')) {
        String hexColor = colorStr.substring(1);
        if (hexColor.length == 6) {
          return Color(int.parse('0xFF$hexColor'));
        }
      }
    } catch (e) {
      appLog('解析颜色失败: $colorStr, $e');
    }
    return Colors.white; // 默认白色
  }

  // 在视频播放状态变化时同步弹幕控制器状态
  void _syncDanmakuControllerState() {
    if (_danmakuController == null) {
      appLog('弹幕控制器未初始化');
      return;
    }

    if (_videoPlayerController != null &&
        _videoPlayerController!.value.isPlaying) {
      if (!_danmakuRunning) {
        appLog('视频播放中，恢复弹幕控制器');
        _danmakuController!.resume();
        _danmakuRunning = true;
      }
    } else {
      if (_danmakuRunning) {
        appLog('视频已暂停，暂停弹幕控制器');
        _danmakuController!.pause();
        _danmakuRunning = false;
      }
    }
  }

  /// 显示控制层（临时）
  void _showControlsTemporarily() {
    if (!mounted) return;

    _controlsTimer?.cancel();
    _controlsTimer = Timer(Duration(seconds: 3), () {
      if (mounted && _showControls) {
        setState(() {
          _showControls = false;
        });
      }
    });
  }

  /// 横屏专用：右侧弹出选集弹窗
  void _showLandscapeEpisodePopup() {
    showGeneralDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: "关闭",
      transitionDuration: Duration(milliseconds: 250),
      transitionBuilder: (context, anim1, anim2, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: Offset(1, 0),
            end: Offset(0, 0),
          ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeOut)),
          child: child,
        );
      },
      pageBuilder: (context, anim1, anim2) {
        final double popupWidth = MediaQuery.of(context).size.width * 0.45;
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(24),
                bottomLeft: Radius.circular(24),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  width: popupWidth,
                  height: double.infinity,
                  color: Colors.black.withValues(alpha: 0.7),
                  child: Column(
                    children: [
                      // 标题（无关闭按钮）
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 20,
                          right: 8,
                          top: 18,
                          bottom: 8,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '视频选集',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      // 全屏选集只展示剧集，不展示播放源。
                      const SizedBox(height: 8),
                      // 选集列表
                      Expanded(
                        child: Container(
                          padding: EdgeInsets.all(16),
                          child: _currentPlayFromIndex < _playUrlsList.length
                              ? GridView.builder(
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: Responsive.gridCount(
                                          context,
                                        ),
                                        childAspectRatio: 2.5,
                                        crossAxisSpacing: 12,
                                        mainAxisSpacing: 12,
                                      ),
                                  itemCount:
                                      _playUrlsList[_currentPlayFromIndex]
                                          .length,
                                  itemBuilder: (context, index) {
                                    final episode =
                                        _playUrlsList[_currentPlayFromIndex][index];
                                    final isSelected =
                                        _currentEpisodeIndex == index;
                                    return OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor: isSelected
                                            ? _primaryColor
                                            : Colors.white10,
                                        side: BorderSide(
                                          color: isSelected
                                              ? _primaryColor
                                              : Colors.white24,
                                          width: 2,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                        minimumSize: Size(0, 40),
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 0,
                                        ),
                                      ),
                                      onPressed: () {
                                        Navigator.of(context).pop();
                                        if (_currentEpisodeIndex != index) {
                                          _switchEpisode(index);
                                        }
                                      },
                                      child: Text(
                                        episode['name'] ?? '第${index + 1}集',
                                        style: TextStyle(
                                          color: isSelected
                                              ? Colors.white
                                              : Colors.white70,
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          fontSize: 16,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  },
                                )
                              : Center(
                                  child: Text(
                                    '无可用剧集',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 修改选集弹窗调用逻辑：横屏用右侧弹窗，竖屏用原有弹窗
  void _showPlaySourcePopup() {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    if (isLandscape) {
      _showLandscapeEpisodePopup();
    } else {
      // 原有竖屏弹窗逻辑
      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (context) {
          return StatefulBuilder(
            builder: (context, setState) {
              return Container(
                height: MediaQuery.of(context).size.height * 0.7,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                ),
                child: Column(
                  children: [
                    // 标题栏
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '选择播放源和剧集',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              AppIcons.close,
                              color: Colors.white,
                              size: 20,
                            ),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                    Divider(color: Colors.grey.withValues(alpha: 0.3)),

                    // 播放源选择1
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Row(
                        children: [
                          Text(
                            '播放源:',
                            style: TextStyle(color: Colors.black, fontSize: 16),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: List.generate(
                                  _playFromList.length,
                                  (index) => Padding(
                                    padding: const EdgeInsets.only(right: 10),
                                    child: GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          _currentPlayFromIndex = index;
                                        });
                                      },
                                      child: Container(
                                        width: 70,
                                        alignment: Alignment.center,
                                        padding: EdgeInsets.symmetric(
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _currentPlayFromIndex == index
                                              ? _primaryColor
                                              : Colors.grey[200],
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                        child: Text(
                                          _playFromList[index],
                                          style: TextStyle(
                                            color:
                                                _currentPlayFromIndex == index
                                                ? Colors.white
                                                : Colors.black87,
                                            fontWeight: FontWeight.w500,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 16),

                    // 排序控制
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '剧集列表:',
                            style: TextStyle(color: Colors.black, fontSize: 16),
                          ),
                          Row(
                            children: [
                              Text(
                                '排序:',
                                style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 14,
                                ),
                              ),
                              SizedBox(width: 8),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.grey.withValues(
                                    alpha: 0.3,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                ),
                                onPressed: () {
                                  setState(() {
                                    _isReverseSort = !_isReverseSort;
                                  });
                                },
                                child: Row(
                                  children: [
                                    Text(
                                      _isReverseSort ? '倒序' : '正序',
                                      style: TextStyle(
                                        color: Colors.black,
                                        fontSize: 14,
                                      ),
                                    ),
                                    Icon(
                                      _isReverseSort
                                          ? AppIcons.arrowDown
                                          : AppIcons.arrowUp,
                                      color: Colors.black,
                                      size: 14,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 8),

                    // 剧集列表
                    Expanded(
                      child: _currentPlayFromIndex < _playUrlsList.length
                          ? GridView.builder(
                              padding: EdgeInsets.all(16),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: Responsive.gridCount(
                                      context,
                                      compact: 5,
                                      itemWidth: 150,
                                    ),
                                    childAspectRatio: 1.5,
                                    crossAxisSpacing: 8,
                                    mainAxisSpacing: 8,
                                  ),
                              itemCount:
                                  _playUrlsList[_currentPlayFromIndex].length,
                              itemBuilder: (context, index) {
                                final actualIndex = _isReverseSort
                                    ? _playUrlsList[_currentPlayFromIndex]
                                              .length -
                                          1 -
                                          index
                                    : index;
                                final episode =
                                    _playUrlsList[_currentPlayFromIndex][actualIndex];
                                final isSelected =
                                    _currentEpisodeIndex == actualIndex;

                                return ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isSelected
                                        ? _primaryColor
                                        : Colors.grey.withValues(alpha: 0.3),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  onPressed: () {
                                    Navigator.pop(context);
                                    if (_currentEpisodeIndex != actualIndex) {
                                      this.setState(() {
                                        _currentEpisodeIndex = actualIndex;
                                      });
                                      _switchEpisode(actualIndex);
                                    }
                                  },
                                  child: Text(
                                    episode['name'] ?? '第${actualIndex + 1}集',
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.black87,
                                      fontSize: 13,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              },
                            )
                          : Center(
                              child: Text(
                                '无可用剧集',
                                style: TextStyle(color: Colors.black),
                              ),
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
  }

  /// 横屏专用：右侧弹出倍速选择弹窗
  void _showLandscapeSpeedPopup() {
    showGeneralDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: "关闭",
      transitionDuration: Duration(milliseconds: 250),
      transitionBuilder: (context, anim1, anim2, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: Offset(1, 0),
            end: Offset(0, 0),
          ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeOut)),
          child: child,
        );
      },
      pageBuilder: (context, anim1, anim2) {
        final double popupWidth = MediaQuery.of(context).size.width * 3 / 16;
        final double popupHeight = MediaQuery.of(context).size.height;
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(24),
                bottomLeft: Radius.circular(24),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  width: popupWidth,
                  height: popupHeight,
                  color: Colors.black.withValues(alpha: 0.7),
                  child: Column(
                    children: [
                      // 标题（无关闭按钮）
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 20,
                          right: 8,
                          top: 18,
                          bottom: 8,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '视频倍速',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      // 倍速选项
                      Expanded(
                        child: ListView.builder(
                          padding: EdgeInsets.symmetric(
                            vertical: 16,
                            horizontal: 16,
                          ),
                          itemCount: _speedOptions.length,
                          itemBuilder: (context, index) {
                            final speed = _speedOptions[index];
                            final isSelected = _playbackSpeed == speed;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16.0),
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: isSelected
                                      ? _primaryColor
                                      : Colors.white10,
                                  side: BorderSide(
                                    color: isSelected
                                        ? _primaryColor
                                        : Colors.white24,
                                    width: 2,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  minimumSize: Size(0, 40),
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 0,
                                  ),
                                ),
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  if (_videoPlayerController != null &&
                                      _videoPlayerController!
                                          .value
                                          .isInitialized) {
                                    _videoPlayerController!.setPlaybackSpeed(
                                      speed,
                                    );
                                    setState(() {
                                      _playbackSpeed = speed;
                                      // 同步弹幕速度
                                      _danmakuDuration =
                                          _danmakuDurationOrigin / speed;
                                      _updateDanmakuOption(
                                        duration: _danmakuDuration,
                                      );
                                    });
                                  }
                                },
                                child: Text(
                                  '${speed}x',
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.white70,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 显示播放速度选择弹窗
  void _showPlaybackSpeedPopup() {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    if (isLandscape) {
      _showLandscapeSpeedPopup();
    } else {
      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (context) {
          return Container(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.9),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    '播放速度',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Divider(color: Colors.grey.withValues(alpha: 0.3)),
                Wrap(
                  spacing: 8.0,
                  runSpacing: 8.0,
                  alignment: WrapAlignment.center,
                  children: _speedOptions.map((speed) {
                    final isSelected = _playbackSpeed == speed;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4.0),
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isSelected
                              ? _primaryColor
                              : Colors.grey.withValues(alpha: 0.3),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                          if (_videoPlayerController != null &&
                              _videoPlayerController!.value.isInitialized) {
                            _videoPlayerController!.setPlaybackSpeed(speed);
                            setState(() {
                              _playbackSpeed = speed;
                              // 同步弹幕速度
                              _danmakuDuration = _danmakuDurationOrigin / speed;
                              _updateDanmakuOption(duration: _danmakuDuration);
                            });
                          }
                        },
                        child: Text(
                          '${speed}x',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                SizedBox(height: 16),
              ],
            ),
          );
        },
      );
    }
  }

  /// 切换弹幕开关（同时控制弹幕控制器和发送入口）
  void _toggleDanmaku() {
    final enabled = !_danmakuEnabled;
    setState(() => _danmakuEnabled = enabled);
    if (enabled) {
      _danmakuController?.resume();
      _danmakuRunning = true;
    } else {
      _danmakuController?.pause();
      _danmakuController?.clear();
      _danmakuRunning = false;
      _danmakuInputController.clear();
      FocusScope.of(context).unfocus();
    }
  }

  /// 发送弹幕（入库到后台弹幕管理，同时本地即时上屏）
  Future<void> _sendDanmaku(String text) async {
    final content = text.trim();
    if (content.isEmpty) return;
    if (!_danmakuEnabled) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先打开弹幕开关')));
      return;
    }
    if (_danmakuController == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('弹幕尚未加载，请稍后再试')));
      return;
    }
    try {
      await _apiManager.addDanmaku(
        vodId: widget.vodId,
        episodeIndex: _currentEpisodeIndex,
        content: content,
        time: _currentVideoPosition / 1000.0,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('弹幕发送失败: $e')));
      return;
    }
    if (!mounted) return;
    _addDanmaku(content, Colors.white);
    _danmakuInputController.clear();
    FocusScope.of(context).unfocus();
  }

  /// 竖屏点击“发送弹幕”弹出输入框
  Future<void> _showDanmakuInputDialog() async {
    if (!_danmakuEnabled) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先打开弹幕开关')));
      return;
    }
    _danmakuInputController.clear();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('发送弹幕'),
        content: TextField(
          controller: _danmakuInputController,
          autofocus: true,
          maxLines: 1,
          decoration: const InputDecoration(
            hintText: '输入弹幕内容',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) {
            _sendDanmaku(value);
            Navigator.of(ctx).pop();
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              _sendDanmaku(_danmakuInputController.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('发送'),
          ),
        ],
      ),
    );
  }

  void _shareVideo() {
    final raw = _apiManager.baseUrl.trim();
    final domain = Uri.tryParse(raw)?.origin ?? raw;
    Clipboard.setData(ClipboardData(text: domain));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('链接已复制')));
    _reportTaskProgress('share_vod');
  }

  /// 弹出创建房间输入框。房间名可修改，密码允许为空。
  Future<void> _showCreateWatchRoomDialog() async {
    final user = UserStore().user;
    if (user == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先登录后再使用一起看')));
      return;
    }
    if (_isCreatingWatchRoom) return;

    final displayName = user.nickname.isNotEmpty
        ? user.nickname
        : user.username;
    final nameController = TextEditingController(text: '$displayName的一起看');
    final passwordController = TextEditingController();

    final result = await context.showSafeDialog<Map<String, String>>(
      builder: (ctx) => AlertDialog(
        title: const Text('创建一起看房间'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: '房间名称',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: '房间密码（可不填）',
                helperText: '留空则创建公开房间',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = nameController.text.trim();
              if (name.isEmpty) {
                ScaffoldMessenger.of(ctx)
                    .showSnackBar(const SnackBar(content: Text('请输入房间名称')));
                return;
              }
              Navigator.of(ctx).pop(<String, String>{
                'roomName': name,
                'password': passwordController.text,
              });
            },
            child: const Text('创建'),
          ),
        ],
      ),
    );

    nameController.dispose();
    passwordController.dispose();
    if (!mounted || result == null) return;

    await _startWatchTogether(
      roomName: result['roomName'] ?? '$displayName的一起看',
      password: result['password'] ?? '',
    );
  }

  /// 从当前影片开启一起看：创建房间并复用已解析的播放地址。
  Future<void> _startWatchTogether({
    required String roomName,
    String password = '',
  }) async {
    if (_isCreatingWatchRoom) return;
    final legacyUser = UserStore().user;
    final sessionUser = Session.instance.user;
    if (legacyUser == null && sessionUser == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先登录后再使用一起看')));
      return;
    }

    final vodName =
        _videoDetail?['vod_name']?.toString() ?? '影片 ${widget.vodId}';
    final displayName =
        (legacyUser?.nickname.isNotEmpty == true
                ? legacyUser!.nickname
                : legacyUser?.username.isNotEmpty == true
                ? legacyUser!.username
                : sessionUser?.nickname.isNotEmpty == true
                ? sessionUser!.nickname
                : sessionUser?.username ?? '')
            .trim();
    final resolvedUserId =
        int.tryParse(legacyUser?.userId ?? '') ?? sessionUser?.id ?? 0;

    setState(() => _isCreatingWatchRoom = true);
    try {
      String? safePlayUrl = _currentPlayUrl.trim();
      if (safePlayUrl.isEmpty) {
        safePlayUrl = null;
      } else {
        // 仅过滤明显非法的 HTML/空串，保留 http/https/本地代理地址，避免创建房间时丢失可播放地址
        final looksInvalid =
            safePlayUrl.contains('<') ||
            safePlayUrl.contains('>') ||
            safePlayUrl.toLowerCase() == 'null';
        if (looksInvalid) safePlayUrl = null;
      }
      String currentRawUrl = (_currentRawUrl ?? '').trim();
      if (currentRawUrl.isEmpty &&
          _playUrlsList.isNotEmpty &&
          _currentPlayFromIndex < _playUrlsList.length) {
        final eps = _playUrlsList[_currentPlayFromIndex];
        if (_currentEpisodeIndex >= 0 && _currentEpisodeIndex < eps.length) {
          currentRawUrl = (eps[_currentEpisodeIndex]['url'] ?? '').trim();
        }
      }
      // 播放后创建房间：优先复用内存直链；缺失时从 Redis 缓存取回（详情页播放成功已写入）。
      if (safePlayUrl == null) {
        final cached = await MobileApi.instance.getWatchResolvedPlayCache(
          vodId: widget.vodId,
          sourceIndex: _currentPlayFromIndex,
          episodeIndex: _currentEpisodeIndex,
          rawUrl: currentRawUrl,
        );
        if (cached != null && cached.trim().isNotEmpty) {
          safePlayUrl = cached.trim();
        }
      }

      final info = await _apiManager.createAndJoinWatchRoom(
        roomName: roomName,
        vodId: widget.vodId,
        vodName: vodName,
        userName: displayName.isNotEmpty ? displayName : '用户$resolvedUserId',
        password: password,
        userId: resolvedUserId,
        // 复用详情页已解析的直链，其他人进房无需再次解析
        playUrl: safePlayUrl,
        episodeIndex: _currentEpisodeIndex,
        sourceIndex: _currentPlayFromIndex,
        rawUrl: currentRawUrl,
      );
      if (!mounted) return;

      // 把当前实际播放成功的请求头带给房间播放器（优先），避免复用失败候选导致播放失败。
      final headers = <String, String>{..._currentHeaders};
      if (_playFromList.isNotEmpty &&
          _currentPlayFromIndex < _playFromList.length) {
        final referer =
            _playerMap[_playFromList[_currentPlayFromIndex]]?['referer']
                ?.toString() ??
            '';
        // 仅在没有更具体的 Referer 时补充来源配置
        if (referer.isNotEmpty && !headers.containsKey('Referer')) {
          headers['Referer'] = referer;
        }
      }
      // 房间页有自己的播放器，先暂停详情页播放器避免双音轨。
      final wasPlaying = _videoPlayerController?.value.isPlaying ?? false;
      if (wasPlaying) {
        _videoPlayerController?.pause();
        if (mounted) setState(() => _isPlaying = false);
      }
      final route = MaterialPageRoute<void>(
        builder: (_) => WatchRoomPage(
          roomId: int.tryParse(info['room_id']?.toString() ?? '') ?? 0,
          roomName: info['room_name']?.toString() ?? roomName,
          wsUrl: info['ws_url']?.toString(),
          tcpPort: int.tryParse(info['tcp_port']?.toString() ?? '') ?? 0,
          password: password,
          vodId: widget.vodId,
          vodName: vodName,
          // 播放中创建房间时直接复用已解析地址，不重复解析
          playUrl: safePlayUrl,
          headers: headers.isNotEmpty ? headers : null,
          initialSourceIndex: _currentPlayFromIndex,
          initialEpisodeIndex: _currentEpisodeIndex,
        ),
      );
      if (mounted) {
        // 直接 push：避免导航防抖误拦截导致“创建成功但不进房间”
        await Navigator.of(context).push(route);
      }
      // 从房间返回后通知列表页刷新，保证刚创建的房间可见。
      notifyWatchRoomChanged();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('开启一起看失败: $e')));
    } finally {
      if (mounted) {
        setState(() => _isCreatingWatchRoom = false);
      }
    }
  }

  /// 浏览当前影片的公开一起看房间。
  void _browseWatchRooms() {
    final vodName = _videoDetail?['vod_name']?.toString() ?? '';
    context.pushSafe(
      MaterialPageRoute(
        builder: (_) =>
            WatchTogetherPage(vodId: widget.vodId, vodName: vodName),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showInitialLoading = false; // 进入详情页不阻塞加载
    return PopScope(
      canPop: !_isFullScreen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isFullScreen) _toggleFullScreen();
      },
      child: _isFullScreen
          ? Scaffold(
              backgroundColor: Colors.black,
              resizeToAvoidBottomInset: false,
              body: SafeArea(child: _buildStackedVideoPlayer()),
            )
          : Scaffold(
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF1A1C24)
                  : const Color(0xFFF8F9FC),
              resizeToAvoidBottomInset: false,
              body: SafeArea(
                bottom: false,
                child: showInitialLoading
                    ? Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                            child: Row(
                              children: [
                                IconButton(
                                  icon: const Icon(AppIcons.back),
                                  onPressed: () =>
                                      Navigator.of(context).maybePop(),
                                ),
                                const SizedBox(width: 4),
                                const Expanded(
                                  child: Text(
                                    '视频详情',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Expanded(
                            child: Center(child: AppLoadingGif(size: 56)),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          SizedBox(
                            key: _pipVideoKey,
                            height: _playerHeight,
                            width: double.infinity,
                            child: _buildStackedVideoPlayer(),
                          ),
                          Expanded(child: _buildContent()),
                        ],
                      ),
              ),
            ),
    );
  }

  // 新增：重构后的视频播放器区域（Stack+Positioned）
  Widget _buildStackedVideoPlayer() {
    final hasPlayer =
        _videoPlayerController != null &&
        _videoPlayerController!.value.isInitialized;
    return Stack(
      children: [
        // 黑色背景，始终在最底层
        Container(color: Colors.black),
        // 1. 视频画面（media_kit 渲染，保持原有自定义控件样式）
        if (_videoPlayerController != null)
          _videoPlayerController!.buildView(
            fit: _videoFit,
            aspectRatio: _videoAspectRatio,
          ),
        // 2. 弹幕控件（PiP 窗口内不渲染 Flutter 叠加层，避免黑边和闪烁）
        // 详情打开时先显示页面内容，播放器/弹幕等在点击播放后再加载，避免首屏被播放器初始化拖慢。
        if (hasPlayer && _danmakuEnabled && !_isInPip)
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: _danmakuOpacity,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return DanmakuScreen(
                      key: _danmuKey,
                      createdController: (DanmakuController e) {
                        _danmakuController = e;
                      },
                      option: DanmakuOption(
                        fontSize: _danmakuFontSize,
                        fontWeight: _danmakuFontWeight,
                        duration: _danmakuDuration,
                        staticDuration: _danmakuStaticDuration,
                        strokeWidth: _danmakuStrokeWidth,
                        massiveMode: _danmakuMassiveMode,
                        hideScroll: _danmakuHideScroll,
                        hideTop: _danmakuHideTop,
                        hideBottom: _danmakuHideBottom,
                        hideSpecial: _danmakuHideSpecial,
                        safeArea: _danmakuSafeArea,
                        lineHeight: _danmakuLineHeight,
                      ),
                      size: constraints.biggest,
                    );
                  },
                ),
              ),
            ),
          ),
        // 3. 加载指示器，始终居中
        if (_isLoading && !_isInPip)
          Positioned.fill(
            child: Container(
              color: Colors.black.withValues(alpha: 0.12),
              alignment: Alignment.center,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(width: 10),
                    Text(
                      '正在加载',
                      style: TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        // 4. 错误提示
        if (_errorMessage != null && !_isLoading)
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(AppIcons.error, color: Colors.white70, size: 40),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () {
                    if (_currentPlayUrl.isNotEmpty) {
                      _lastInitializedUrl = null;
                      _playerErrorRetryCount = 0;
                      _initializePlayer(
                        _currentPlayUrl,
                        rawUrl: _currentRawUrl,
                        headers: _currentHeaders,
                      );
                    } else {
                      _startPlayback();
                    }
                  },
                  icon: const Icon(AppIcons.refresh, size: 18),
                  label: const Text('重试'),
                ),
              ],
            ),
          ),
        // 手势区域
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final hasPlayer =
                _videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized;
            if (!hasPlayer) {
              _startPlayback();
              return;
            }
            setState(() {
              _showControls = !_showControls;
            });
            if (_showControls) _showControlsTemporarily();
          },
          onDoubleTap: () {
            _togglePlay();
          },
          onLongPressStart: (_) async {
            if (_videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized) {
              _lastPlaybackSpeed = _videoPlayerController!.value.playbackSpeed;
              await _videoPlayerController!.setPlaybackSpeed(_longPressSpeed);
              // 弹幕速度同步加快
              _danmakuDurationOrigin = _danmakuDuration;
              setState(() {
                _danmakuDuration = _danmakuDurationOrigin / _longPressSpeed;
                _updateDanmakuOption(duration: _danmakuDuration);
                _showSpeedTip = true;
              });
              _speedTipAnimController?.forward(from: 0);
            }
          },
          onLongPressEnd: (_) async {
            if (_videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized) {
              await _videoPlayerController!.setPlaybackSpeed(
                _lastPlaybackSpeed,
              );
              // 恢复弹幕速度
              setState(() {
                _danmakuDuration = _danmakuDurationOrigin;
                _updateDanmakuOption(duration: _danmakuDuration);
              });
              _speedTipAnimController?.reverse();
              Future.delayed(Duration(milliseconds: 200), () {
                if (mounted) {
                  setState(() {
                    _showSpeedTip = false;
                  });
                }
              });
            }
          },
          // 横向拖动快进/快退
          onHorizontalDragStart: (details) {
            if (_videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized) {
              _horizontalDragStartDx = details.globalPosition.dx;
              _seekStartPosition =
                  _videoPlayerController!.value.position.inSeconds;
              _seekOffsetSeconds = 0;
              setState(() {
                _showSeekIndicator = true;
              });
            }
          },
          onHorizontalDragUpdate: (details) {
            if (_horizontalDragStartDx != null &&
                _videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized) {
              final dx = details.globalPosition.dx - _horizontalDragStartDx!;
              // 每50像素快进/快退5秒
              _seekOffsetSeconds = (dx / 50 * 5).round();
              setState(() {});
            }
          },
          onHorizontalDragEnd: (details) {
            if (_horizontalDragStartDx != null &&
                _videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized) {
              final int duration =
                  _videoPlayerController!.value.duration.inSeconds;
              int target = _seekStartPosition + _seekOffsetSeconds;
              if (target < 0) target = 0;
              if (target > duration) target = duration;
              _videoPlayerController!.seekTo(Duration(seconds: target));
              setState(() {
                _showSeekIndicator = false;
                _seekOffsetSeconds = 0;
              });
            }
            _horizontalDragStartDx = null;
          },
          // 缩小亮度/音量调节区域
          onVerticalDragStart: (details) {
            final screenWidth = MediaQuery.of(context).size.width;
            final dx = details.globalPosition.dx;
            if (dx < screenWidth / 4) {
              _gestureType = 'brightness';
              _initialFocalPoint = details.globalPosition;
            } else if (dx > screenWidth * 3 / 4) {
              _gestureType = 'volume';
              _initialFocalPoint = details.globalPosition;
            } else {
              _gestureType = null;
            }
          },
          onVerticalDragUpdate: (details) {
            if (_gestureType == null) return;
            final delta = _initialFocalPoint.dy - details.globalPosition.dy;
            final screenHeight = MediaQuery.of(context).size.height;
            final change = delta / (screenHeight / 2);
            if (_gestureType == 'brightness') {
              _setBrightness(_brightnessValue + change);
            } else if (_gestureType == 'volume') {
              _setVolume(_volumeValue + change);
            }
            _initialFocalPoint = details.globalPosition;
          },
          onVerticalDragEnd: (details) {
            _gestureType = null;
          },
          child: Container(
            color: Colors.transparent,
            width: double.infinity,
            height: double.infinity,
          ),
        ),
        // 拖动快进/快退指示器
        if (_showSeekIndicator && _seekOffsetSeconds != 0)
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _seekOffsetSeconds > 0
                        ? AppIcons.fastForward
                        : AppIcons.fastRewind,
                    color: Colors.white,
                    size: 32,
                  ),
                  SizedBox(width: 8),
                  Text(
                    '${_seekOffsetSeconds > 0 ? '快进' : '快退'}${_seekOffsetSeconds.abs()}秒',
                    style: TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ],
              ),
            ),
          ),
        // 亮度指示器
        if (_brightnessIndicator)
          Positioned(
            left: 20,
            top: MediaQuery.of(context).size.height / 2 - 50,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  const Icon(
                    AppIcons.brightness,
                    color: Colors.white,
                    size: 22,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${(_brightnessValue * 100).toInt()}%',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        // 音量指示器1
        if (_volumeIndicator)
          Positioned(
            right: 20,
            top: MediaQuery.of(context).size.height / 2 - 50,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  const Icon(AppIcons.volume, color: Colors.white, size: 22),
                  const SizedBox(height: 5),
                  Text(
                    '${(_volumeValue * 100).toInt()}%',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        // 锁头按钮（横屏时右侧中间，距离右边16px）
        if (MediaQuery.of(context).orientation == Orientation.landscape &&
            _showControls &&
            !_isInPip)
          Positioned(
            right: 16,
            top: MediaQuery.of(context).size.height / 2 - 28,
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _isLocked = !_isLocked;
                  if (_isLocked) {
                    _showControls = false;
                  }
                });
              },
              child: CircleAvatar(
                radius: 28,
                backgroundColor: Colors.black.withValues(alpha: 0.5),
                child: Icon(
                  _isLocked ? AppIcons.unlock : AppIcons.lock,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
          ),
        // 顶部控制栏（只显示顶部一行）
        if (!_isLocked &&
            _showControls &&
            !_isLoading &&
            !_isInPip &&
            _errorMessage == null)
          Positioned(top: 0, left: 0, right: 0, child: _buildPlayerTopBar()),
        // 底部控制栏（横屏两行/竖屏一行）
        if (!_isLocked &&
            _showControls &&
            !_isLoading &&
            !_isInPip &&
            _errorMessage == null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedPadding(
              duration: Duration(milliseconds: 200),
              padding: EdgeInsets.only(bottom: 0),
              child: _buildPlayerBottomBar(),
            ),
          ),
        // 隐藏时底部进度条
        if (!_isLocked &&
            !_showControls &&
            !_isLoading &&
            !_isInPip &&
            _errorMessage == null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ClipRRect(
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(8)),
              child: LinearProgressIndicator(
                value: _videoProgress,
                backgroundColor: Colors.black.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
                minHeight: 3,
              ),
            ),
          ),
        // 长按2倍速提示
        if (_showSpeedTip && _speedTipAnim != null)
          Positioned(
            top: 16,
            left: 0,
            right: 0,
            child: Builder(
              builder: (context) {
                final isLandscape =
                    MediaQuery.of(context).orientation == Orientation.landscape;
                final double fontSize = isLandscape ? 18 : 15;
                final EdgeInsets padding = isLandscape
                    ? EdgeInsets.symmetric(horizontal: 16, vertical: 8)
                    : EdgeInsets.symmetric(horizontal: 8, vertical: 5);
                final double borderRadius = isLandscape ? 18 : 14;
                return FadeTransition(
                  opacity: _speedTipAnim!,
                  child: ScaleTransition(
                    scale: _speedTipAnim!,
                    child: Center(
                      child: Container(
                        padding: padding,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(borderRadius),
                        ),
                        child: Text(
                          '2倍加速中',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: fontSize,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  // 新增：顶部控制栏（原Column顶部一行）1
  Widget _buildPlayerTopBar() {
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
          if (!_isFullScreen)
            IconButton(
              icon: const Icon(AppIcons.back, color: Colors.white, size: 22),
              onPressed: () {
                Navigator.of(context).pop();
              },
              splashRadius: 22,
            ),
          Expanded(
            child: Text(
              _videoDetail?['vod_name'] ?? '',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
                shadows: [
                  Shadow(
                    color: Colors.black54,
                    blurRadius: 6,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // TV / PC 是接收端，不显示发送端入口；只有手机/平板可以搜索设备。
          if (isMobilePlatform && !false && !_isFirstPlay)
            IconButton(
              icon: Icon(AppIcons.cast, size: 24, color: Colors.white),
              tooltip: '投屏',
              onPressed: _showCastScreenPopup,
              splashRadius: 22,
            ),
          if (!_isFirstPlay)
            IconButton(
              icon: Icon(AppIcons.pip, size: 24, color: Colors.white),
              tooltip: '画中画',
              onPressed: _enterPip,
              splashRadius: 22,
            ),
          // 新增"更多"按钮，仅横屏显示
          if (MediaQuery.of(context).orientation == Orientation.landscape)
            IconButton(
              icon: Icon(AppIcons.more, size: 24, color: Colors.white),
              onPressed: _showLandscapeAspectRatioPopup,
              splashRadius: 22,
            ),
          if (MediaQuery.of(context).orientation == Orientation.landscape)
            Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center, // 关键：让内容紧凑居1
              children: [
                if (MediaQuery.of(context).orientation == Orientation.landscape)
                  SizedBox(
                    width: 36,
                    height: 40,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: Icon(
                            _getBatteryIcon(),
                            size: 24,
                            color: Colors.white,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: Text(
                            _currentTime,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              shadows: [
                                Shadow(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  blurRadius: 2,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  // 新增：底部控制栏（横屏两行/竖屏一行）1
  Widget _buildPlayerBottomBar() {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    if (_videoPlayerController == null) {
      return SizedBox.shrink();
    }
    if (isLandscape) {
      return ValueListenableBuilder<PlayerValue>(
        valueListenable: _videoPlayerController!,
        builder: (context, value, child) {
          final position = value.position;
          final duration = value.duration;
          final isPlaying = value.isPlaying;
          final progress = duration.inMilliseconds > 0
              ? (position.inMilliseconds / duration.inMilliseconds).clamp(
                  0.0,
                  1.0,
                )
              : 0.0;
          final shownProgress = _isDraggingProgress ? _dragProgress : progress;
          final shownPositionMs = _isDraggingProgress
              ? (duration.inMilliseconds * _dragProgress).round()
              : position.inMilliseconds;
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.7),
                  Colors.transparent,
                ],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 第一行：时间+进度条+总时长
                Row(
                  children: [
                    Text(
                      _formatDurationHMS(shownPositionMs),
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 2,
                          thumbShape: RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: RoundSliderOverlayShape(
                            overlayRadius: 12,
                          ),
                        ),
                        child: Slider(
                          value: shownProgress.clamp(0.0, 1.0),
                          onChangeStart: duration.inMilliseconds > 0
                              ? (v) {
                                  setState(() {
                                    _isDraggingProgress = true;
                                    _dragProgress = v.clamp(0.0, 1.0);
                                  });
                                }
                              : null,
                          onChanged: duration.inMilliseconds > 0
                              ? (v) {
                                  setState(() {
                                    _dragProgress = v.clamp(0.0, 1.0);
                                  });
                                }
                              : null,
                          onChangeEnd: duration.inMilliseconds > 0
                              ? (v) {
                                  final seekTo =
                                      (duration.inMilliseconds *
                                              v.clamp(0.0, 1.0))
                                          .round();
                                  _videoPlayerController?.seekTo(
                                    Duration(milliseconds: seekTo),
                                  );
                                  setState(() {
                                    _isDraggingProgress = false;
                                    _dragProgress = v.clamp(0.0, 1.0);
                                  });
                                }
                              : null,
                          activeColor: _primaryColor,
                          inactiveColor: Colors.white24,
                        ),
                      ),
                    ),
                    Text(
                      _formatDurationHMS(duration.inMilliseconds),
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
                SizedBox(height: 0),
                // 第二行：功能按钮（复用原有Row）
                _buildPlayerControlsRow(
                  isPlaying,
                  position,
                  duration,
                  progress,
                ),
              ],
            ),
          );
        },
      );
    }
    // 竖屏也用ValueListenableBuilder
    return ValueListenableBuilder<PlayerValue>(
      valueListenable: _videoPlayerController!,
      builder: (context, value, child) {
        final position = value.position;
        final duration = value.duration;
        final isPlaying = value.isPlaying;
        final progress = duration.inMilliseconds > 0
            ? (position.inMilliseconds / duration.inMilliseconds).clamp(
                0.0,
                1.0,
              )
            : 0.0;
        final shownProgress = _isDraggingProgress ? _dragProgress : progress;
        final shownPositionMs = _isDraggingProgress
            ? (duration.inMilliseconds * _dragProgress).round()
            : position.inMilliseconds;
        return Container(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
            ),
          ),
          child: Row(
            children: [
              // 上一集
              IconButton(
                icon: const Icon(
                  AppIcons.skipPrev,
                  size: 22,
                  color: Colors.white,
                ),
                onPressed:
                    (_currentPlayFromIndex < _playUrlsList.length &&
                        _currentEpisodeIndex > 0)
                    ? () => _switchEpisode(_currentEpisodeIndex - 1)
                    : null,
                splashRadius: 22,
                tooltip: '上一集',
              ),
              // 播放/暂停
              IconButton(
                icon: Icon(
                  isPlaying ? AppIcons.pause : AppIcons.play,
                  size: 24,
                  color: Colors.white,
                ),
                onPressed: () {
                  if (isPlaying) {
                    _videoPlayerController?.pause();
                  } else {
                    _videoPlayerController?.play();
                  }
                },
                splashRadius: 22,
                tooltip: isPlaying ? '暂停' : '播放',
              ),
              // 下一集
              IconButton(
                icon: const Icon(
                  AppIcons.skipNext,
                  size: 22,
                  color: Colors.white,
                ),
                onPressed:
                    (_currentPlayFromIndex < _playUrlsList.length &&
                        _currentEpisodeIndex + 1 <
                            _playUrlsList[_currentPlayFromIndex].length)
                    ? () => _switchEpisode(_currentEpisodeIndex + 1)
                    : null,
                splashRadius: 22,
                tooltip: '下一集',
              ),
              // 已播放时间
              Text(
                _formatDurationHMS(shownPositionMs),
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
              // 进度条
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: RoundSliderOverlayShape(overlayRadius: 12),
                  ),
                  child: Slider(
                    value: shownProgress.clamp(0.0, 1.0),
                    onChangeStart: duration.inMilliseconds > 0
                        ? (v) {
                            setState(() {
                              _isDraggingProgress = true;
                              _dragProgress = v.clamp(0.0, 1.0);
                            });
                          }
                        : null,
                    onChanged: duration.inMilliseconds > 0
                        ? (v) {
                            setState(() {
                              _dragProgress = v.clamp(0.0, 1.0);
                            });
                          }
                        : null,
                    onChangeEnd: duration.inMilliseconds > 0
                        ? (v) {
                            final seekTo =
                                (duration.inMilliseconds * v.clamp(0.0, 1.0))
                                    .round();
                            _videoPlayerController?.seekTo(
                              Duration(milliseconds: seekTo),
                            );
                            setState(() {
                              _isDraggingProgress = false;
                              _dragProgress = v.clamp(0.0, 1.0);
                            });
                          }
                        : null,
                    activeColor: _primaryColor,
                    inactiveColor: Colors.white24,
                  ),
                ),
              ),
              // 总时长
              Text(
                _formatDurationHMS(duration.inMilliseconds),
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
              // 全屏
              IconButton(
                icon: Icon(
                  _isFullScreen ? AppIcons.fullscreenExit : AppIcons.fullscreen,
                  size: 24,
                  color: Colors.white,
                ),
                onPressed: _toggleFullScreen,
                splashRadius: 22,
              ),
            ],
          ),
        );
      },
    );
  }

  // 新增：横屏底部功能按钮行（原横屏第二行Row）
  Widget _buildPlayerControlsRow(
    bool isPlaying,
    Duration position,
    Duration duration,
    double progress,
  ) {
    return AnimatedPadding(
      duration: Duration(milliseconds: 200),
      padding: EdgeInsets.only(bottom: 0),
      child: Row(
        children: [
          // 上一集
          IconButton(
            icon: const Icon(AppIcons.skipPrev, size: 22, color: Colors.white),
            onPressed:
                (_currentPlayFromIndex < _playUrlsList.length &&
                    _currentEpisodeIndex > 0)
                ? () => _switchEpisode(_currentEpisodeIndex - 1)
                : null,
            splashRadius: 22,
            tooltip: '上一集',
          ),
          // 播放/暂停
          IconButton(
            icon: Icon(
              isPlaying ? AppIcons.pause : AppIcons.play,
              size: 24,
              color: Colors.white,
            ),
            onPressed: () {
              if (isPlaying) {
                _videoPlayerController?.pause();
              } else {
                _videoPlayerController?.play();
              }
            },
            splashRadius: 22,
            tooltip: isPlaying ? '暂停' : '播放',
          ),
          // 下一集
          IconButton(
            icon: const Icon(AppIcons.skipNext, size: 22, color: Colors.white),
            onPressed:
                (_currentPlayFromIndex < _playUrlsList.length &&
                    _currentEpisodeIndex + 1 <
                        _playUrlsList[_currentPlayFromIndex].length)
                ? () => _switchEpisode(_currentEpisodeIndex + 1)
                : null,
            splashRadius: 22,
            tooltip: '下一集',
          ),
          // 弹幕显示开关
          IconButton(
            icon: Icon(
              _danmakuEnabled ? AppIcons.danmakuOn : AppIcons.danmakuOff,
              size: 24,
              color: Colors.white,
            ),
            tooltip:
                _danmakuErrorMessage ?? (_isLoadingDanmaku ? '弹幕加载中' : '弹幕开关'),
            onPressed: _toggleDanmaku,
            splashRadius: 22,
          ),
          // 中间弹幕设置+输入框（用Expanded包裹）或Spacer
          if (_danmakuEnabled)
            Expanded(
              child: Row(
                children: [
                  // 弹幕设置
                  // 弹幕设置
                  IconButton(
                    icon: Icon(
                      AppIcons.danmakuSettings,
                      size: 24,
                      color: Colors.white,
                    ),
                    onPressed: _danmakuEnabled
                        ? _showLandscapeDanmakuSettingPopup
                        : null,
                    splashRadius: 22,
                  ),
                  // 输入框
                  Expanded(
                    child: Container(
                      height: 32,
                      margin: EdgeInsets.symmetric(horizontal: 4),
                      child: TextField(
                        controller: _danmakuInputController,
                        enabled: _danmakuEnabled,
                        style: TextStyle(color: Colors.white, fontSize: 13),
                        decoration: InputDecoration(
                          hintText: '发送弹幕',
                          hintStyle: TextStyle(
                            color: Colors.white54,
                            fontSize: 13,
                          ),
                          filled: true,
                          fillColor: Colors.black26,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 0,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              AppIcons.sendHorizontal,
                              color: Colors.white,
                              size: 18,
                            ),
                            onPressed: _danmakuEnabled
                                ? () =>
                                      _sendDanmaku(_danmakuInputController.text)
                                : null,
                          ),
                        ),
                        onTap: () {
                          setState(() {
                            _showControls = true;
                          });
                        },
                        onSubmitted: _danmakuEnabled
                            ? (text) => _sendDanmaku(text)
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            const Spacer(),
          // 右侧功能按钮组
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 倍速按钮（只显示"倍速"二字，点击弹出右侧倍速选择弹窗）0
              TextButton(
                onPressed: _showPlaybackSpeedPopup,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size(0, 40),
                ),
                child: Text(
                  '倍速',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              // 选集按钮
              TextButton(
                onPressed: _showPlaySourcePopup,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size(0, 40),
                ),
                child: Text(
                  '选集',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              // 全屏
              IconButton(
                icon: Icon(
                  _isFullScreen ? AppIcons.fullscreenExit : AppIcons.fullscreen,
                  size: 20,
                  color: Colors.white,
                ),
                onPressed: _toggleFullScreen,
                splashRadius: 22,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 构建内容区域
  Widget _buildContent() {
    final bool showInitialLoading = false; // 进入详情页不阻塞加载
    return Column(
      children: [
        _buildDanmakuTabBar(),
        Expanded(
          child: showInitialLoading
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                )
              : PageView(
                  controller: _pageController,
                  onPageChanged: (index) {
                    setState(() {
                      _currentTab = index == 0
                          ? '详情'
                          : (index == 1 ? '评论' : '影评');
                      _builtTabs.add(index);
                      if (_currentTab == '评论' &&
                          _commentList.isEmpty &&
                          !_isLoadingComments) {
                        _fetchComments();
                      }
                      if (_currentTab == '影评') {
                        _fetchScoreDetails();
                        _fetchScoreReviews();
                      }
                    });
                  },
                  children: [
                    NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (!_showRecommendations &&
                            n.metrics.maxScrollExtent > 0 &&
                            n.metrics.pixels >=
                                n.metrics.maxScrollExtent - 300) {
                          setState(() => _showRecommendations = true);
                        }
                        return false;
                      },
                      child: SingleChildScrollView(
                        controller: _mainScrollController,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AdsManager.instance.bannerAdWidget(
                              enabled: AdsConfig.adDetailBannerEnabled,
                            ), // 播放器下面SDK广告位
                            _buildVideoInfo(),
                            if (_showRecommendations)
                              _buildRelatedVideos()
                            else
                              const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                    _builtTabs.contains(1)
                        ? Column(
                            children: [
                              CustomAdWidget(
                                position: 5,
                                height: 80,
                                margin: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                              ),
                              AdsManager.instance.bannerAdWidget(
                                enabled: AdsConfig.adDetailBannerEnabled,
                              ),
                              Expanded(child: _buildComments()),
                            ],
                          )
                        : const SizedBox.shrink(),
                    _builtTabs.contains(2)
                        ? Column(
                            children: [
                              AdsManager.instance.bannerAdWidget(
                                enabled: AdsConfig.adDetailBannerEnabled,
                              ),
                              Expanded(child: _buildReviews()),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ],
                ),
        ),
      ],
    );
  }

  // 构建视频信息区域
  Widget _buildVideoInfo() {
    if (_videoDetail == null) {
      return const SizedBox.shrink();
    }

    const accent = Color(0xFF2FA36B);
    const accentSoft = Color(0xFFEAF7F1);
    final scheme = Theme.of(context).colorScheme;
    final cardBg = scheme.surface;
    final textMain = scheme.onSurface;
    final textSub = scheme.onSurfaceVariant;

    // 后端返回的数值字段（vod_up、vod_hits 等）可能是 int，直接赋给 String
    // 会在 release 模式抛出类型错误导致页面灰屏，统一做安全字符串转换。
    final String title = (_videoDetail!['vod_name'] ?? '').toString();
    final String remarks = (_videoDetail!['vod_remarks'] ?? '').toString();
    final String year = (_videoDetail!['vod_year'] ?? '').toString();
    final String director = (_videoDetail!['vod_director'] ?? '').toString();
    String type = '';
    final dynamic typeRaw =
        _videoDetail?['type_name'] ??
        _videoDetail?['vod_type_name'] ??
        _videoDetail?['typeName'] ??
        _videoDetail?['vod_class'];
    if (typeRaw != null && typeRaw.toString().trim().isNotEmpty) {
      type = typeRaw.toString().trim();
    } else {
      final dynamic t = _videoDetail?['type'];
      if (t is Map) {
        type = (t['type_name'] ?? t['name'] ?? '').toString().trim();
      } else if (t != null &&
          t.toString().trim().isNotEmpty &&
          int.tryParse(t.toString().trim()) == null) {
        type = t.toString().trim();
      }
    }
    final String status = (_videoDetail!['vod_remarks'] ?? '').toString();
    final String content = (_videoDetail!['vod_content'] ?? '').toString();
    final String pic = MobileApi.instance.imageUrl(
      (_videoDetail?['vod_pic'] ?? '').toString(),
    );
    final episodesCount = _currentPlayFromIndex < _playUrlsList.length
        ? _playUrlsList[_currentPlayFromIndex].length
        : 0;

    Widget actionItem({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      VoidCallback? onLongPress,
      Color? iconColor,
      Color? bgColor,
    }) {
      final ic = iconColor ?? const Color(0xFF374151);
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: bgColor ?? const Color(0xFFF3F5F8),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 21, color: ic),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF6B7280),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      color: Colors.transparent,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomAdWidget(
            position: 4,
            height: 80,
            margin: const EdgeInsets.only(bottom: 10),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 96,
                        height: 136,
                        child: pic.isNotEmpty
                            ? Image.network(
                                pic,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  color: const Color(0xFFF0F2F5),
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    AppIcons.poster,
                                    color: Color(0xFFBFC5CE),
                                    size: 30,
                                  ),
                                ),
                              )
                            : Container(
                                color: const Color(0xFFF0F2F5),
                                alignment: Alignment.center,
                                child: const Icon(
                                  AppIcons.poster,
                                  color: Color(0xFFBFC5CE),
                                  size: 30,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: 20,
                                    height: 1.25,
                                    fontWeight: FontWeight.w800,
                                    color: textMain,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () => _showBlurbDetailBottomSheet(
                                  title,
                                  content,
                                  year,
                                  director,
                                  status,
                                  type,
                                  _averageScore,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '详情',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: textSub,
                                      ),
                                    ),
                                    Icon(
                                      AppIcons.next,
                                      size: 18,
                                      color: textSub,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (type.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accentSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    type,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: accent,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              if (remarks.isNotEmpty)
                                Text(
                                  remarks,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textSub,
                                  ),
                                ),
                              if (episodesCount > 0 &&
                                  (remarks.isEmpty ||
                                      !RegExp(r'\d+\s*集|全$|完结|更新')
                                          .hasMatch(remarks)))
                                Text(
                                  '共$episodesCount集',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textSub,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            (_watchingCount != null && _watchingCount! > 0)
                                ? '$_watchingCount 人在看'
                                : (content.isNotEmpty
                                      ? content
                                            .replaceAll(RegExp(r'<[^>]*>'), '')
                                            .trim()
                                      : (year.isNotEmpty ? year : '精彩内容持续更新')),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: textSub),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 4,
                  runSpacing: 8,
                  children: [
                    actionItem(
                      icon: Icons.swap_horiz_rounded,
                      label: '换源',
                      onTap: _showSourceSwitchSheet,
                    ),
                    actionItem(
                      icon: _isLiked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      label: _isLiked ? '已赞' : '点赞',
                      iconColor: _isLiked
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF374151),
                      bgColor: _isLiked
                          ? const Color(0xFFFEECEC)
                          : const Color(0xFFF3F5F8),
                      onTap: _toggleLike,
                    ),
                    actionItem(
                      icon: _isFavorited
                          ? AppIcons.favoriteOn
                          : AppIcons.favoriteOff,
                      label: _isFavorited ? '已收藏' : '收藏',
                      iconColor: _isFavorited
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFF374151),
                      bgColor: _isFavorited
                          ? const Color(0xFFFFF8E8)
                          : const Color(0xFFF3F5F8),
                      onTap: _toggleFavorite,
                    ),
                    actionItem(
                      icon: AppIcons.download,
                      label: '下载',
                      onTap: _showDownloadSheet,
                    ),
                    if (MobileApi.cachedModuleConfig?['watch_together'] !=
                        false)
                      actionItem(
                        icon: AppIcons.watchTogether,
                        label: '建房间',
                        onTap: _showCreateWatchRoomDialog,
                        onLongPress: _browseWatchRooms,
                      ),
                    actionItem(
                      icon: AppIcons.share,
                      label: '分享',
                      onTap: _shareVideo,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: accentSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        AppIcons.playCircle,
                        size: 16,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '播放源',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textMain,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '共$episodesCount集',
                      style: TextStyle(fontSize: 12, color: textSub),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _playFromList.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, idx) {
                      final selected = idx == _currentPlayFromIndex;
                      final count = idx < _playUrlsList.length
                          ? _playUrlsList[idx].length
                          : 0;
                      return GestureDetector(
                        onTap: () {
                          if (!selected) _switchPlayFrom(idx);
                        },
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              margin: const EdgeInsets.only(top: 6, right: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? accentSoft
                                    : const Color(0xFFF5F6F8),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected ? accent : Colors.transparent,
                                  width: 1,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                _playFromList[idx],
                                style: TextStyle(
                                  color: selected
                                      ? accent
                                      : const Color(0xFF4B5563),
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? accent
                                      : const Color(0xFFE5E7EB),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '$count',
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: selected
                                        ? Colors.white
                                        : const Color(0xFF6B7280),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: accentSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        AppIcons.playlist,
                        size: 14,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '选集',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textMain,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: _showEpisodeMoreSheet,
                      child: Row(
                        children: [
                          Text(
                            '展开',
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context).colorScheme.onSurface
                                  .withValues(alpha: 0.6),
                            ),
                          ),
                          Icon(
                            AppIcons.next,
                            size: 18,
                            color: Colors.grey[500],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _currentPlayFromIndex < _playUrlsList.length
                        ? _playUrlsList[_currentPlayFromIndex].length
                        : 0,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, idx) {
                      final selected = idx == _currentEpisodeIndex;
                      final episode = _playUrlsList[_currentPlayFromIndex][idx];
                      return GestureDetector(
                        onTap: () {
                          if (!selected) _switchEpisode(idx);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 84),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? accentSoft
                                : const Color(0xFFF5F6F8),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected ? accent : Colors.transparent,
                              width: 1,
                            ),
                          ),
                          child: selected
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _PlayingWaveIcon(color: accent, size: 14),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        episode['name'] ?? '第${idx + 1}集',
                                        style: const TextStyle(
                                          color: Color(0xFF2FA36B),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                )
                              : Text(
                                  episode['name'] ?? '第${idx + 1}集',
                                  style: const TextStyle(
                                    color: Color(0xFF374151),
                                    fontWeight: FontWeight.w500,
                                    fontSize: 13,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                AdsManager.instance.bannerAdWidget(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showEpisodeMoreSheet() {
    int sheetSourceIndex = _currentPlayFromIndex;
    bool asc = true;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheet) {
            final rawEpisodes = sheetSourceIndex < _playUrlsList.length
                ? _playUrlsList[sheetSourceIndex]
                : const <Map<String, String>>[];
            final episodes = asc ? rawEpisodes : rawEpisodes.reversed.toList();
            int displayToReal(int displayIndex) =>
                asc ? displayIndex : (rawEpisodes.length - 1 - displayIndex);
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 16,
                        right: 10,
                        top: 14,
                        bottom: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            AppIcons.playlist,
                            color: Colors.grey[500],
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: RichText(
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: '选集',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                    ),
                                  ),
                                  TextSpan(
                                    text: '  (更新至第${rawEpisodes.length}集)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey[500],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.grey[100],
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                AppIcons.close,
                                color: Colors.grey[500],
                                size: 18,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_playFromList.isNotEmpty)
                      SizedBox(
                        height: 42,
                        child: Row(
                          children: [
                            Expanded(
                              child: ListView.separated(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                scrollDirection: Axis.horizontal,
                                itemCount: _playFromList.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 10),
                                itemBuilder: (context, idx) {
                                  final selected = idx == sheetSourceIndex;
                                  final count = idx < _playUrlsList.length
                                      ? _playUrlsList[idx].length
                                      : 0;
                                  return GestureDetector(
                                    onTap: () =>
                                        setSheet(() => sheetSourceIndex = idx),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Container(
                                          margin: const EdgeInsets.only(
                                            top: 6,
                                            right: 6,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: selected
                                                ? Colors.white
                                                : const Color(0xFFF3F4F6),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color: selected
                                                  ? _primaryColor
                                                  : Colors.transparent,
                                              width: 1.2,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            _playFromList[idx],
                                            style: TextStyle(
                                              color: selected
                                                  ? Colors.black87
                                                  : Colors.grey[600],
                                              fontSize: 13,
                                              fontWeight: selected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          right: 0,
                                          top: 0,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                              vertical: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? _primaryColor
                                                  : const Color(0xFFE5E7EB),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              '$count',
                                              style: TextStyle(
                                                fontSize: 9,
                                                color: selected
                                                    ? Colors.white
                                                    : Colors.grey[700],
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                            GestureDetector(
                              onTap: () => setSheet(() => asc = !asc),
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  right: 16,
                                  left: 4,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      asc
                                          ? AppIcons.arrowUp
                                          : AppIcons.arrowDown,
                                      size: 14,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.7),
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      asc ? '正序' : '倒序',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.7),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Container(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.58,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: GridView.builder(
                        shrinkWrap: true,
                        physics: const ClampingScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 4,
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 2.2,
                            ),
                        itemCount: episodes.length,
                        itemBuilder: (context, idx) {
                          final realIdx = displayToReal(idx);
                          final selected =
                              realIdx == _currentEpisodeIndex &&
                              sheetSourceIndex == _currentPlayFromIndex;
                          final isCurrent = selected;
                          final episode = episodes[idx];
                          return GestureDetector(
                            onTap: () {
                              Navigator.pop(context);
                              if (sheetSourceIndex != _currentPlayFromIndex) {
                                _switchPlayFrom(sheetSourceIndex).then((_) {
                                  if (mounted &&
                                      realIdx != _currentEpisodeIndex)
                                    _switchEpisode(realIdx);
                                });
                              } else if (!selected) {
                                _switchEpisode(realIdx);
                              }
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.white
                                    : const Color(0xFFF3F4F6),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? _primaryColor
                                      : Colors.transparent,
                                  width: 1.2,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Stack(
                                children: [
                                  Center(
                                    child: Text(
                                      episode['name'] ?? '第${realIdx + 1}集',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: selected
                                            ? Colors.black87
                                            : Colors.grey[700],
                                        fontSize: 14,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (isCurrent)
                                    Positioned(
                                      right: 6,
                                      bottom: 4,
                                      child: _PlayingWaveIcon(
                                        color: _primaryColor,
                                        size: 12,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // 详情弹窗
  void _showBlurbDetailBottomSheet(
    String title,
    String content,
    String year,
    String director,
    String status,
    String type,
    double? score,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          minChildSize: 0.3,
          maxChildSize: 0.95,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF1E2238)
                    : kGlassSurfaceLight,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 顶部标题和关闭按钮
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.blue,
                              shape: BoxShape.circle,
                            ),
                            padding: EdgeInsets.all(6),
                            child: Icon(
                              AppIcons.close,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 评分
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '评分：',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Icon(AppIcons.star, color: Color(0xFFF2C6B4), size: 18),
                        SizedBox(width: 4),
                        Text(
                          score != null ? score.toStringAsFixed(1) : '-',
                          style: TextStyle(
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 年份
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '年份：',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          year,
                          style: TextStyle(
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 状态
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '状态：',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          status,
                          style: TextStyle(
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 分类
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '分类：',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          type,
                          style: TextStyle(
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 详情标题
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Text(
                          '详情',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // 详情内容
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 0,
                      ),
                      children: [
                        Text(
                          content.isNotEmpty ? content : '暂无详情',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: 14,
                            height: 1.5,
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
      },
    );
  }

  // 构建评论内容（列表 + 底部固定输入框）
  Widget _buildComments() {
    late final Widget list;

    if (_isLoadingComments) {
      list = Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
          ),
        ),
      );
    } else if (_commentErrorMessage != null) {
      list = Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            _commentErrorMessage!,
            style: TextStyle(color: Colors.red),
          ),
        ),
      );
    } else if (_commentList.isEmpty) {
      list = Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text('暂无评论', style: TextStyle(color: _secondaryTextColor)),
        ),
      );
    } else {
      list = ListView.builder(
        shrinkWrap: true,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _commentList.length,
        itemBuilder: (context, index) {
          final comment = _commentList[index] is Map
              ? Map<String, dynamic>.from(_commentList[index] as Map)
              : <String, dynamic>{};
          final portraitUrl = (comment['user_portrait'] ?? '').toString();
          final name = (comment['comment_name'] ?? '匿名用户').toString();
          final content = (comment['comment_content'] ?? '').toString();
          final time = _formatCommentTime(
            int.tryParse((comment['comment_time'] ?? 0).toString()) ?? 0,
          );
          final commentId =
              int.tryParse((comment['comment_id'] ?? 0).toString()) ?? 0;
          final repliesRaw = comment['replies'];
          final replies = repliesRaw is List ? repliesRaw : const [];

          Widget avatar() {
            final has =
                portraitUrl.isNotEmpty &&
                portraitUrl != 'null' &&
                (portraitUrl.startsWith('http://') ||
                    portraitUrl.startsWith('https://'));
            return CircleAvatar(
              radius: 18,
              backgroundColor: Colors.grey.withValues(alpha: 0.2),
              backgroundImage: has
                  ? CachedNetworkImageProvider(portraitUrl)
                  : null,
              child: has
                  ? null
                  : const Icon(
                      Icons.person,
                      size: 18,
                      color: Color(0xFF9CA3AF),
                    ),
            );
          }

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                avatar(),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              style: TextStyle(
                                fontSize: 13,
                                color: _secondaryTextColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 12,
                              color: _secondaryTextColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        content,
                        style: const TextStyle(fontSize: 14, height: 1.4),
                      ),
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _replyToCommentId = commentId;
                            _replyToName = name;
                          });
                        },
                        child: Text(
                          '回复',
                          style: TextStyle(
                            fontSize: 12,
                            color: _secondaryTextColor,
                          ),
                        ),
                      ),
                      if (replies.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.grey.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final r in replies.take(3))
                                Builder(
                                  builder: (context) {
                                    final rm = r is Map
                                        ? Map<String, dynamic>.from(r)
                                        : <String, dynamic>{};
                                    final rname = (rm['comment_name'] ?? '匿名用户')
                                        .toString();
                                    final rcontent =
                                        (rm['comment_content'] ?? '')
                                            .toString();
                                    final rid =
                                        int.tryParse(
                                          (rm['comment_id'] ?? 0).toString(),
                                        ) ??
                                        0;
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: GestureDetector(
                                        onTap: () {
                                          setState(() {
                                            _replyToCommentId = rid > 0
                                                ? rid
                                                : commentId;
                                            _replyToName = rname;
                                          });
                                        },
                                        child: RichText(
                                          text: TextSpan(
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurface,
                                            ),
                                            children: [
                                              TextSpan(
                                                text: '$rname：',
                                                style: TextStyle(
                                                  color: _secondaryTextColor,
                                                ),
                                              ),
                                              TextSpan(text: rcontent),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              if (replies.length > 3)
                                GestureDetector(
                                  onTap: () => _showRepliesSheet(comment),
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      '共${replies.length}条回复 >',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.blueAccent,
                                      ),
                                    ),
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
          );
        },
      );
    }

    return Column(
      children: [
        Expanded(child: list),
        _buildDetailCommentInputBar(),
      ],
    );
  }

  void _showRepliesSheet(Map<String, dynamic> comment) {
    final repliesRaw = comment['replies'];
    final replies = repliesRaw is List ? repliesRaw : const [];
    final name = (comment['comment_name'] ?? '匿名用户').toString();
    final content = (comment['comment_content'] ?? '').toString();
    final time = _formatCommentTime(
      int.tryParse((comment['comment_time'] ?? 0).toString()) ?? 0,
    );
    final portraitUrl = (comment['user_portrait'] ?? '').toString();
    final commentId =
        int.tryParse((comment['comment_id'] ?? 0).toString()) ?? 0;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.75,
          decoration: BoxDecoration(
            color: Theme.of(ctx).brightness == Brightness.dark
                ? const Color(0xFF1E2230)
                : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[400],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '讨论详情',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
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
              const Divider(height: 1),
              ListTile(
                leading: CircleAvatar(
                  backgroundImage:
                      (portraitUrl.startsWith('http://') ||
                          portraitUrl.startsWith('https://'))
                      ? CachedNetworkImageProvider(portraitUrl)
                      : null,
                  child:
                      (portraitUrl.startsWith('http://') ||
                          portraitUrl.startsWith('https://'))
                      ? null
                      : const Icon(Icons.person),
                ),
                title: Text(name),
                subtitle: Text(content),
                trailing: Text(
                  time,
                  style: TextStyle(fontSize: 12, color: _secondaryTextColor),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  itemCount: replies.length,
                  itemBuilder: (context, i) {
                    final rm = replies[i] is Map
                        ? Map<String, dynamic>.from(replies[i] as Map)
                        : <String, dynamic>{};
                    final rname = (rm['comment_name'] ?? '匿名用户').toString();
                    final rcontent = (rm['comment_content'] ?? '').toString();
                    final rtime = _formatCommentTime(
                      int.tryParse((rm['comment_time'] ?? 0).toString()) ?? 0,
                    );
                    final rportrait = (rm['user_portrait'] ?? '').toString();
                    final rid =
                        int.tryParse((rm['comment_id'] ?? 0).toString()) ?? 0;
                    return ListTile(
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundImage:
                            (rportrait.startsWith('http://') ||
                                rportrait.startsWith('https://'))
                            ? CachedNetworkImageProvider(rportrait)
                            : null,
                        child:
                            (rportrait.startsWith('http://') ||
                                rportrait.startsWith('https://'))
                            ? null
                            : const Icon(Icons.person, size: 16),
                      ),
                      title: Text(rname),
                      subtitle: Text(rcontent),
                      trailing: Text(
                        rtime,
                        style: TextStyle(
                          fontSize: 12,
                          color: _secondaryTextColor,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _replyToCommentId = rid > 0 ? rid : commentId;
                          _replyToName = rname;
                        });
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 评论页底部输入框
  Widget _buildDetailCommentInputBar() {
    final hint = _replyToName != null && _replyToName!.isNotEmpty
        ? '回复 @$_replyToName'
        : '发表你的评论...';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyToName != null && _replyToName!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '回复 @$_replyToName',
                        style: TextStyle(
                          fontSize: 12,
                          color: _secondaryTextColor,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _replyToCommentId = null;
                          _replyToName = null;
                        });
                      },
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: _secondaryTextColor,
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentInputController,
                    maxLines: 1,
                    textInputAction: TextInputAction.send,
                    decoration: glassInputDecoration(context, hint),
                    onSubmitted: (_) => _submitDetailComment(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _isSubmittingComment ? null : _submitDetailComment,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: _isSubmittingComment
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('发送'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 提交当前详情页评论
  Future<void> _submitDetailComment() async {
    final content = _commentInputController.text.trim();
    if (content.isEmpty) return;
    if (UserStore().user == null) {
      Navigator.of(context).push(GlassPageRoute(page: const LoginPage()));
      return;
    }

    setState(() => _isSubmittingComment = true);
    try {
      await MobileApi.instance.addComment(
        widget.vodId,
        content,
        mid: widget.mid,
        pid: _replyToCommentId ?? 0,
      );
      if (!mounted) return;
      _commentInputController.clear();
      setState(() {
        _replyToCommentId = null;
        _replyToName = null;
      });
      _fetchComments();
      _reportTaskProgress('post_comment');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('评论发表失败: $e')));
    } finally {
      if (mounted) setState(() => _isSubmittingComment = false);
    }
  }

  // 构建相关推荐
  Widget _buildRelatedVideos() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1A1D2E) : Colors.white;
    final titleColor = isDark ? Colors.white : Colors.black;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              '相关推荐',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: titleColor,
              ),
            ),
          ),
          const SizedBox(height: 0),
          VideoStreaming(
            currentVideoId: _videoDetail?['vod_id'] != null
                ? int.tryParse(_videoDetail!['vod_id'].toString())
                : null,
            typeId: _videoDetail?['type_id'] != null
                ? int.tryParse(_videoDetail!['type_id'].toString())
                : null,
          ),
        ],
      ),
    );
  }

  // 格式化评论时间
  String _formatCommentTime(int timestamp) {
    final dateTime = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return '${difference.inDays}天前';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}小时前';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}分钟前';
    } else {
      return '刚刚';
    }
  }

  /// 上报任务进度；未登录或接口失败静默忽略。
  void _reportTaskProgress(String action) {
    if (UserStore().user == null) {
      Navigator.of(context).push(GlassPageRoute(page: const LoginPage()));
      return;
    }
    _apiManager.reportTask(action).catchError((_) {});
  }

  // 添加必要的方法
  void _togglePlay() {
    if (_videoPlayerController != null &&
        _videoPlayerController!.value.isInitialized) {
      if (_isPlaying) {
        _videoPlayerController!.pause();
      } else {
        _videoPlayerController!.play();
      }
      setState(() {
        _isPlaying = !_isPlaying;
      });
      return;
    }
    // 未初始化时，触发首次播放
    _startPlayback();
  }

  void _toggleFullScreen() async {
    final next = !_isFullScreen;
    setState(() {
      _isFullScreen = next;
    });

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      // Desktop: fullscreen is handled by the in-app layout state.
      return;
    }

    if (next) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  String _formatDurationHMS(int milliseconds) {
    final duration = Duration(milliseconds: milliseconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    } else {
      return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
  }

  // 新增：画面设置弹窗
  void _showLandscapeAspectRatioPopup() {
    showGeneralDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: '关闭',
      transitionDuration: const Duration(milliseconds: 250),
      transitionBuilder: (context, anim1, anim2, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeOut)),
          child: child,
        );
      },
      pageBuilder: (context, anim1, anim2) {
        final popupWidth = MediaQuery.of(context).size.width * 0.42;
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(24),
                bottomLeft: Radius.circular(24),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  width: popupWidth.clamp(300.0, 420.0),
                  height: double.infinity,
                  color: Colors.black.withValues(alpha: 0.78),
                  child: StatefulBuilder(
                    builder: (ctx, setSheet) {
                      Widget section(String title, Widget child) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            child,
                          ],
                        ),
                      );
                      Widget chip(
                        String label,
                        bool selected,
                        VoidCallback onTap,
                      ) => GestureDetector(
                        onTap: onTap,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? _primaryColor
                                : Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: selected
                                  ? _primaryColor
                                  : Colors.white.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: selected ? Colors.white : Colors.white70,
                              fontSize: 13,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      );
                      return SafeArea(
                        left: false,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    '播放设置',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => Navigator.pop(ctx),
                                  child: const Icon(
                                    Icons.close,
                                    color: Colors.white70,
                                    size: 22,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Divider(color: Colors.white24, height: 1),
                            const SizedBox(height: 14),
                            section(
                              '画面比例',
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final e in const [
                                    ('适应', AspectRatioMode.auto),
                                    ('铺满', AspectRatioMode.cover),
                                    ('拉伸', AspectRatioMode.stretch),
                                    ('16:9', AspectRatioMode.ratio16_9),
                                    ('9:16', AspectRatioMode.ratio9_16),
                                    ('4:3', AspectRatioMode.ratio4_3),
                                  ])
                                    chip(e.$1, _aspectRatioMode == e.$2, () {
                                      setState(() => _aspectRatioMode = e.$2);
                                      setSheet(() {});
                                      _updatePlayerAspectRatio();
                                    }),
                                ],
                              ),
                            ),
                            section(
                              '播放倍数',
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final speed in _speedOptions)
                                    chip(
                                      '${speed}x',
                                      _playbackSpeed == speed,
                                      () async {
                                        if (_videoPlayerController != null &&
                                            _videoPlayerController!
                                                .value
                                                .isInitialized) {
                                          await _videoPlayerController!
                                              .setPlaybackSpeed(speed);
                                          setState(() {
                                            _playbackSpeed = speed;
                                            _danmakuDuration =
                                                _danmakuDurationOrigin / speed;
                                            _updateDanmakuOption(
                                              duration: _danmakuDuration,
                                            );
                                          });
                                          setSheet(() {});
                                        }
                                      },
                                    ),
                                ],
                              ),
                            ),
                            section(
                              '长按倍速',
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final speed in _speedOptions)
                                    chip(
                                      '${speed}x',
                                      _longPressSpeed == speed,
                                      () {
                                        setState(() => _longPressSpeed = speed);
                                        setSheet(() {});
                                      },
                                    ),
                                ],
                              ),
                            ),
                            section(
                              '片头片尾',
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Expanded(
                                        child: Text(
                                          '跳过片头片尾',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                      Switch.adaptive(
                                        value: _skipIntroOutroEnabled,
                                        activeColor: _primaryColor,
                                        onChanged: (v) {
                                          setState(() {
                                            _skipIntroOutroEnabled = v;
                                            _skipAppliedForCurrentEpisode =
                                                false;
                                            _outroSkipTriggered = false;
                                          });
                                          _saveSkipSettings();
                                          setSheet(() {});
                                        },
                                      ),
                                    ],
                                  ),
                                  const Text(
                                    '开启后对本剧所有集数生效，其他剧不变',
                                    style: TextStyle(
                                      color: Colors.white54,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _skipNumberField(
                                          '片头(秒)',
                                          _introSeconds,
                                          (v) {
                                            _introSeconds = v;
                                            _skipAppliedForCurrentEpisode =
                                                false;
                                            _saveSkipSettings();
                                            setSheet(() {});
                                            setState(() {});
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _skipNumberField(
                                          '片尾(秒)',
                                          _outroSeconds,
                                          (v) {
                                            _outroSeconds = v;
                                            _outroSkipTriggered = false;
                                            _saveSkipSettings();
                                            setSheet(() {});
                                            setState(() {});
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            section(
                              '定时关闭',
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  chip('关闭', _sleepTimerMode == 'off', () {
                                    setState(_cancelSleepTimer);
                                    setSheet(() {});
                                  }),
                                  chip('30分钟', _sleepTimerMode == '30', () {
                                    setState(() {
                                      _sleepTimerMode = '30';
                                      _startSleepTimer(
                                        duration: const Duration(minutes: 30),
                                      );
                                    });
                                    setSheet(() {});
                                  }),
                                  chip('60分钟', _sleepTimerMode == '60', () {
                                    setState(() {
                                      _sleepTimerMode = '60';
                                      _startSleepTimer(
                                        duration: const Duration(minutes: 60),
                                      );
                                    });
                                    setSheet(() {});
                                  }),
                                  chip('播完关闭', _sleepTimerMode == 'end', () {
                                    setState(() {
                                      _sleepTimerMode = 'end';
                                      _startSleepTimer(endOfVideo: true);
                                    });
                                    setSheet(() {});
                                  }),
                                  chip(
                                    '指定时间',
                                    _sleepTimerMode == 'custom',
                                    () async {
                                      final now = TimeOfDay.now();
                                      final picked = await showTimePicker(
                                        context: context,
                                        initialTime: now,
                                      );
                                      if (picked == null) return;
                                      final dt = DateTime(
                                        DateTime.now().year,
                                        DateTime.now().month,
                                        DateTime.now().day,
                                        picked.hour,
                                        picked.minute,
                                      );
                                      final target = dt.isBefore(DateTime.now())
                                          ? dt.add(const Duration(days: 1))
                                          : dt;
                                      setState(() {
                                        _startSleepTimer(at: target);
                                      });
                                      setSheet(() {});
                                    },
                                  ),
                                ],
                              ),
                            ),
                            if (_sleepTimerMode != 'off')
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '当前：${_sleepTimerLabel()}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _skipNumberField(
    String label,
    int value,
    ValueChanged<int> onChanged,
  ) {
    final ctrl = TextEditingController(text: value.toString());
    return TextField(
      controller: ctrl,
      keyboardType: TextInputType.number,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        enabledBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.white24),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: _primaryColor),
        ),
        isDense: true,
      ),
      onSubmitted: (v) => onChanged(int.tryParse(v) ?? 0),
      onChanged: (v) => onChanged(int.tryParse(v) ?? 0),
    );
  }

  String get _skipPrefKey => 'skip_intro_outro_${widget.vodId}';

  Future<void> _loadSkipSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool('${_skipPrefKey}_enabled') ?? false;
      final intro = prefs.getInt('${_skipPrefKey}_intro') ?? 0;
      final outro = prefs.getInt('${_skipPrefKey}_outro') ?? 0;
      if (!mounted) return;
      setState(() {
        _skipIntroOutroEnabled = enabled;
        _introSeconds = intro;
        _outroSeconds = outro;
      });
    } catch (_) {}
  }

  Future<void> _saveSkipSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('${_skipPrefKey}_enabled', _skipIntroOutroEnabled);
      await prefs.setInt('${_skipPrefKey}_intro', _introSeconds);
      await prefs.setInt('${_skipPrefKey}_outro', _outroSeconds);
    } catch (_) {}
  }

  void _applyIntroSkipIfNeeded() {
    if (!_skipIntroOutroEnabled || _skipAppliedForCurrentEpisode) return;
    final c = _videoPlayerController;
    if (c == null || !c.value.isInitialized) return;
    final pos = c.value.position.inSeconds;
    if (_introSeconds > 0 && pos < _introSeconds) {
      _skipAppliedForCurrentEpisode = true;
      c.seekTo(Duration(seconds: _introSeconds));
    } else if (pos >= _introSeconds) {
      _skipAppliedForCurrentEpisode = true;
    }
  }

  void _applyOutroSkipIfNeeded() {
    if (!_skipIntroOutroEnabled || _outroSeconds <= 0 || _outroSkipTriggered)
      return;
    final c = _videoPlayerController;
    if (c == null || !c.value.isInitialized) return;
    final dur = c.value.duration.inSeconds;
    final pos = c.value.position.inSeconds;
    if (dur <= 0) return;
    final remaining = dur - pos;
    if (remaining <= _outroSeconds && remaining > 2) {
      _outroSkipTriggered = true;
      if (_playUrlsList.isNotEmpty &&
          _currentPlayFromIndex < _playUrlsList.length) {
        final nextIndex = _currentEpisodeIndex + 1;
        if (nextIndex < _playUrlsList[_currentPlayFromIndex].length) {
          _switchEpisode(nextIndex);
        }
      }
    }
  }

  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerAt = null;
    _sleepTimerMode = 'off';
  }

  void _startSleepTimer({
    Duration? duration,
    DateTime? at,
    bool endOfVideo = false,
  }) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerAt = null;
    if (endOfVideo) {
      _sleepTimerMode = 'end';
      return;
    }
    if (at != null) {
      _sleepTimerMode = 'custom';
      _sleepTimerAt = at;
      duration = at.difference(DateTime.now());
    }
    if (duration == null || duration.isNegative) return;
    _sleepTimer = Timer(duration, () {
      if (!mounted) return;
      _videoPlayerController?.pause();
      setState(() {
        _isPlaying = false;
        _cancelSleepTimer();
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('定时关闭：已暂停播放')));
      }
    });
  }

  String _sleepTimerLabel() {
    switch (_sleepTimerMode) {
      case '30':
        return '30分钟';
      case '60':
        return '60分钟';
      case 'end':
        return '播完关闭';
      case 'custom':
        if (_sleepTimerAt == null) return '指定时间';
        final t = _sleepTimerAt!;
        return '指定 ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      default:
        return '关闭';
    }
  }

  // 新增：根据_aspectRatioMode刷新播放器显示模式
  void _updatePlayerAspectRatio() {
    if (_videoPlayerController == null) return;
    double aspectRatio = 16 / 9;
    BoxFit fit = BoxFit.contain;
    switch (_aspectRatioMode) {
      case AspectRatioMode.auto:
        aspectRatio = _videoPlayerController!.value.aspectRatio;
        fit = BoxFit.contain;
        break;
      case AspectRatioMode.stretch:
        aspectRatio = _playerHeight > 0
            ? MediaQuery.of(context).size.width / _playerHeight
            : 16 / 9;
        fit = BoxFit.fill;
        break;
      case AspectRatioMode.cover:
        aspectRatio = _videoPlayerController!.value.aspectRatio;
        fit = BoxFit.cover;
        break;
      case AspectRatioMode.ratio16_9:
        aspectRatio = 16 / 9;
        fit = BoxFit.contain;
        break;
      case AspectRatioMode.ratio9_16:
        aspectRatio = 9 / 16;
        fit = BoxFit.contain;
        break;
      case AspectRatioMode.ratio4_3:
        aspectRatio = 4 / 3;
        fit = BoxFit.contain;
        break;
    }
    setState(() {
      _videoAspectRatio = aspectRatio;
      _videoFit = fit;
    });
  }

  Future<void> loadDanmakuFromJson(String path) async {
    String data = await rootBundle.loadString(path);
    var jsonMap = json.decode(data);
    if (jsonMap is Map && jsonMap['comments'] is List) {
      for (var item in jsonMap['comments']) {
        _danmakuController?.addDanmaku(
          DanmakuContentItem(item['m'] ?? '', color: Colors.white),
        );
      }
    }
  }

  // 横屏弹幕设置弹窗
  void _showLandscapeDanmakuSettingPopup() {
    showGeneralDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: "关闭",
      transitionDuration: Duration(milliseconds: 250),
      transitionBuilder: (context, anim1, anim2, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: Offset(1, 0),
            end: Offset(0, 0),
          ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeOut)),
          child: child,
        );
      },
      pageBuilder: (context, anim1, anim2) {
        final double popupWidth = MediaQuery.of(context).size.width * 0.45;
        // 离散档位
        final areaValues = [0.0, 0.25, 0.5, 0.75, 1.0];
        final areaLabels = ['0%', '1/4', '1/2', '3/4', '全屏'];
        final sizeValues = [16.0, 17.0, 18.0, 19.0, 20.0, 21.0];
        final sizeLabels = ['16', '17', '18', '19', '20', '21'];
        final strokeValues = [0.8, 1.0, 1.5];
        final strokeLabels = ['纤细', '适中', '粗体'];
        final speedValues = [18.0, 14.0, 10.0, 7.0, 5.0];
        final speedLabels = ['缓慢', '较慢', '适中', '较快', '极快'];
        // 本地变量副本，声明在StatefulBuilder外部
        double areaValue = _danmakuLineHeight; // 用作显示区域，实际可映射到弹幕区域参数
        double sizeValue = _danmakuFontSize;
        double strokeValue = _danmakuStrokeWidth;
        double speedValue = _danmakuDuration;
        double opacity = _danmakuOpacity;
        bool massiveMode = _danmakuMassiveMode;
        // 取最近档位
        int nearestIndex(List<double> values, double v) {
          double minDiff = (values[0] - v).abs();
          int idx = 0;
          for (int i = 1; i < values.length; i++) {
            double diff = (values[i] - v).abs();
            if (diff < minDiff) {
              minDiff = diff;
              idx = i;
            }
          }
          return idx;
        }

        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(24),
                bottomLeft: Radius.circular(24),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return Container(
                      width: popupWidth,
                      height: double.infinity,
                      color: Colors.black.withValues(alpha: 0.7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 顶部标题区
                          Padding(
                            padding: const EdgeInsets.only(
                              left: 20,
                              right: 8,
                              top: 18,
                              bottom: 8,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  '弹幕模式',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(width: 4),
                                Text(
                                  '推荐在精简模式下观影',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.5),
                                    fontSize: 13,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // 模式切换区
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        massiveMode = false;
                                      });
                                      this.setState(() {
                                        _danmakuMassiveMode = false;
                                        _updateDanmakuOption(
                                          massiveMode: false,
                                        );
                                      });
                                    },
                                    child: Container(
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: !massiveMode
                                            ? _primaryColor
                                            : Colors.transparent,
                                        border: Border.all(
                                          color: !massiveMode
                                              ? _primaryColor
                                              : Colors.white.withValues(
                                                  alpha: 0.3,
                                                ),
                                          width: 2,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        '精简模式',
                                        style: TextStyle(
                                          color: !massiveMode
                                              ? Colors.white
                                              : Colors.white70,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 12),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        massiveMode = true;
                                      });
                                      this.setState(() {
                                        _danmakuMassiveMode = true;
                                        _updateDanmakuOption(massiveMode: true);
                                      });
                                    },
                                    child: Container(
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: massiveMode
                                            ? _primaryColor
                                            : Colors.transparent,
                                        border: Border.all(
                                          color: massiveMode
                                              ? _primaryColor
                                              : Colors.white.withValues(
                                                  alpha: 0.3,
                                                ),
                                          width: 2,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        '海量模式',
                                        style: TextStyle(
                                          color: massiveMode
                                              ? Colors.white
                                              : Colors.white70,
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
                          // "弹幕设置"标题
                          Padding(
                            padding: const EdgeInsets.only(
                              left: 20,
                              top: 16,
                              bottom: 8,
                            ),
                            child: Text(
                              '弹幕设置',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          // 弹幕设置区
                          Expanded(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.symmetric(horizontal: 20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // 显示区域
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8.0,
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 80,
                                          child: Text(
                                            '显示区域',
                                            style: TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Slider(
                                            value: nearestIndex(
                                              areaValues,
                                              areaValue,
                                            ).toDouble(),
                                            min: 0,
                                            max: (areaValues.length - 1)
                                                .toDouble(),
                                            divisions: areaValues.length - 1,
                                            onChanged: (v) {
                                              int idx = v.round();
                                              setState(() {
                                                areaValue = areaValues[idx];
                                              });
                                              this.setState(() {
                                                _danmakuLineHeight =
                                                    areaValues[idx];
                                                _updateDanmakuOption(
                                                  lineHeight: areaValues[idx],
                                                );
                                              });
                                            },
                                            activeColor: _primaryColor,
                                            inactiveColor: Colors.white24,
                                          ),
                                        ),
                                        Text(
                                          areaLabels[nearestIndex(
                                            areaValues,
                                            areaValue,
                                          )],
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // 不透明度（连续）
                                  _buildSliderRowSB('不透明度', opacity, 0.2, 1.0, (
                                    v,
                                  ) {
                                    setState(() {
                                      opacity = v;
                                    });
                                    this.setState(() {
                                      _danmakuOpacity = v;
                                      _updateDanmakuOption(opacity: v);
                                    });
                                  }, suffix: '${(opacity * 100).toInt()}%'),
                                  // 弹幕大小
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8.0,
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 80,
                                          child: Text(
                                            '弹幕大小',
                                            style: TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Slider(
                                            value: nearestIndex(
                                              sizeValues,
                                              sizeValue,
                                            ).toDouble(),
                                            min: 0,
                                            max: (sizeValues.length - 1)
                                                .toDouble(),
                                            divisions: sizeValues.length - 1,
                                            onChanged: (v) {
                                              int idx = v.round();
                                              setState(() {
                                                sizeValue = sizeValues[idx];
                                              });
                                              this.setState(() {
                                                _danmakuFontSize =
                                                    sizeValues[idx];
                                                _updateDanmakuOption(
                                                  fontSize: sizeValues[idx],
                                                );
                                              });
                                            },
                                            activeColor: _primaryColor,
                                            inactiveColor: Colors.white24,
                                          ),
                                        ),
                                        Text(
                                          sizeLabels[nearestIndex(
                                            sizeValues,
                                            sizeValue,
                                          )],
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // 弹幕粗细
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8.0,
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 80,
                                          child: Text(
                                            '弹幕粗细',
                                            style: TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Slider(
                                            value: nearestIndex(
                                              strokeValues,
                                              strokeValue,
                                            ).toDouble(),
                                            min: 0,
                                            max: (strokeValues.length - 1)
                                                .toDouble(),
                                            divisions: strokeValues.length - 1,
                                            onChanged: (v) {
                                              int idx = v.round();
                                              setState(() {
                                                strokeValue = strokeValues[idx];
                                              });
                                              this.setState(() {
                                                _danmakuStrokeWidth =
                                                    strokeValues[idx];
                                                _updateDanmakuOption(
                                                  strokeWidth:
                                                      strokeValues[idx],
                                                );
                                              });
                                            },
                                            activeColor: _primaryColor,
                                            inactiveColor: Colors.white24,
                                          ),
                                        ),
                                        Text(
                                          strokeLabels[nearestIndex(
                                            strokeValues,
                                            strokeValue,
                                          )],
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // 弹幕速度
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8.0,
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 80,
                                          child: Text(
                                            '弹幕速度',
                                            style: TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Slider(
                                            value: nearestIndex(
                                              speedValues,
                                              speedValue,
                                            ).toDouble(),
                                            min: 0,
                                            max: (speedValues.length - 1)
                                                .toDouble(),
                                            divisions: speedValues.length - 1,
                                            onChanged: (v) {
                                              int idx = v.round();
                                              setState(() {
                                                speedValue = speedValues[idx];
                                              });
                                              this.setState(() {
                                                _danmakuDuration =
                                                    speedValues[idx];
                                                _updateDanmakuOption(
                                                  duration: speedValues[idx],
                                                );
                                              });
                                            },
                                            activeColor: _primaryColor,
                                            inactiveColor: Colors.white24,
                                          ),
                                        ),
                                        Text(
                                          speedLabels[nearestIndex(
                                            speedValues,
                                            speedValue,
                                          )],
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSliderRowSB(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    String? suffix,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(label, style: TextStyle(color: Colors.white)),
          ),
          Expanded(
            child: Slider(
              value: value,
              min: min,
              max: max,
              onChanged: onChanged,
              activeColor: _primaryColor,
              inactiveColor: Colors.white24,
            ),
          ),
          if (suffix != null)
            Text(suffix, style: TextStyle(color: Colors.white)),
        ],
      ),
    );
  }

  void _listenPipState() {
    _pipStateSubscription = MediaControlService.pipStateChanges.listen((
      inPip,
    ) async {
      if (!mounted || _isInPip == inPip) return;
      setState(() => _isInPip = inPip);

      // Android 的 PiP 仍复用 media_kit 播放器，无需同步；iOS 使用独立 AVPlayer，
      // 进入时暂停主播放器，退出后把进度同步回来，避免双路声音。
      if (!MediaControlService.isIOS) return;
      final controller = _videoPlayerController;
      if (controller == null || !controller.value.isInitialized) return;
      if (inPip) {
        _resumeAfterIosPip = controller.value.isPlaying;
        await controller.pause();
        return;
      }
      final position =
          await MediaControlService.currentPictureInPicturePosition();
      if (!mounted) return;
      final active = _videoPlayerController;
      if (active == null || !active.value.isInitialized) return;
      if (position > Duration.zero) await active.seekTo(position);
      if (_resumeAfterIosPip) await active.play();
      _resumeAfterIosPip = false;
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
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('桌面端暂不支持画中画')));
      }
      return;
    }
    final controller = _videoPlayerController;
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
    if (!controller.value.isPlaying) {
      await controller.play();
    }
    try {
      double ar = controller.value.aspectRatio;
      if (ar.isNaN || ar.isInfinite || ar <= 0) ar = 16 / 9;
      ar = ar.clamp(0.418410, 2.39);
      await MediaControlService.enterPictureInPicture(
        url: _currentPlayUrl,
        headers: _currentHeaders,
        position: controller.value.position,
        aspectRatio: ar,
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

  // 投屏弹窗
  void _showCastScreenPopup() {
    if (!isMobilePlatform || false) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('仅手机/平板支持投屏搜索')));
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return _buildCastScreenSheet();
      },
    );
  }

  Widget _buildCastScreenSheet() {
    return StatefulBuilder(
      builder: (context, setState) {
        Future<void> refreshDevices() async {
          if (!context.mounted) return;
          setState(() {
            _isLoadingDevices = true;
            _castError = null;
          });
          try {
            final devices = await CastScreen.discoverDevice(
              timeout: const Duration(seconds: 3),
              onError: (e) => appLog('error: $e'),
            );
            if (!context.mounted) return;
            setState(() {
              _castDevices = devices;
              _isLoadingDevices = false;
            });
          } catch (e) {
            if (!context.mounted) return;
            setState(() {
              _castError = '发现设备失败: $e';
              _isLoadingDevices = false;
            });
          }
        }

        // 首次进入自动刷新
        if (_castDevices.isEmpty && !_isLoadingDevices) {
          refreshDevices();
        }

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF1E2238)
                : kGlassSurfaceLight,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 顶部栏
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Center(
                          child: Text(
                            '投屏',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          decoration: BoxDecoration(
                            color: _primaryColor,
                            shape: BoxShape.circle,
                          ),
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.close, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1),
                // 设备列表
                if (_isLoadingDevices)
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
                    ),
                  )
                else if (_castError != null)
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Text(
                      _castError!,
                      style: TextStyle(color: Colors.red),
                    ),
                  )
                else if (_castDevices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Text(
                      '未发现可用设备',
                      style: TextStyle(color: Colors.black54),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    itemCount: _castDevices.length,
                    separatorBuilder: (_, _) => Divider(height: 1),
                    itemBuilder: (context, index) {
                      final device = _castDevices[index];
                      return ListTile(
                        leading: Icon(Icons.tv, color: _primaryColor),
                        title: Text(_castDeviceName(device)),
                        onTap: () async {
                          Navigator.pop(context);
                          await _castToDevice(device);
                        },
                      );
                    },
                  ),
                // 投屏控制
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          icon: const Icon(Icons.refresh, color: Colors.white),
                          label: const Text(
                            '刷新设备',
                            style: TextStyle(color: Colors.white),
                          ),
                          onPressed: () => refreshDevices(),
                        ),
                      ),
                      if (_activeCastDevice != null) const SizedBox(width: 12),
                      if (_activeCastDevice != null)
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            icon: const Icon(Icons.stop_circle_outlined),
                            label: const Text('停止投屏'),
                            onPressed: () {
                              Navigator.pop(context);
                              _stopCasting();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _castDeviceName(Device device) {
    final name = device.spec.friendlyName;
    return name.trim().isEmpty ? device.toString() : name;
  }

  Future<void> _castToDevice(Device device, {bool showMessage = true}) async {
    if (!isMobilePlatform || false) return;
    final url = _currentPlayUrl;
    if (url.isEmpty) {
      if (showMessage && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('当前无可用视频地址')));
      }
      return;
    }
    try {
      await MediaControlService.castToDevice(device, url);
      _activeCastDevice = device;
      _lastCastUrl = url;
      if (showMessage && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已投屏到 ${_castDeviceName(device)}')),
        );
      }
    } catch (e) {
      if (showMessage && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('投屏失败: $e')));
      }
    }
  }

  Future<void> _stopCasting() async {
    final device = _activeCastDevice;
    if (device == null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('当前没有投屏设备')));
      }
      return;
    }
    try {
      await MediaControlService.stopCasting(device);
      _activeCastDevice = null;
      _lastCastUrl = '';
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已停止投屏')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('停止投屏失败: $e')));
      }
    }
  }

  // 弹幕输入框+开关+tab一行
  Widget _buildDanmakuTabBar() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 0),
      margin: EdgeInsets.only(top: 4),
      child: Row(
        children: [
          _buildTabButton('详情', 0),
          SizedBox(width: 12),
          _buildTabButton('评论', 1),
          SizedBox(width: 12),
          _buildTabButton('影评', 2),
          if (_reviewList.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 4.0),
              child: Text(
                '(${_reviewList.length})',
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
            ),
          Spacer(),
          // 右侧弹幕输入框+开关始终显示
          Align(
            alignment: Alignment.centerRight,
            child: AnimatedContainer(
              duration: Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              height: 36,
              width: _danmakuEnabled
                  ? MediaQuery.of(context).size.width * 0.38
                  : 48,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisAlignment: _danmakuEnabled
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.end,
                children: [
                  // 发送弹幕和分割线只在开的时候显示
                  if (_danmakuEnabled) ...[
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _showDanmakuInputDialog,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12.0),
                          child: Text(
                            '发送弹幕',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey[800],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 20,
                      color: Colors.grey[300],
                      margin: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    ),
                  ],
                  // 弹幕开关按钮始终显示
                  Padding(
                    padding: const EdgeInsets.only(right: 8.0, left: 4.0),
                    child: GestureDetector(
                      onTap: _toggleDanmaku,
                      child: Icon(
                        _danmakuEnabled
                            ? AppIcons.danmakuOn
                            : AppIcons.danmakuOff,
                        size: 24,
                        color: Colors.grey[800],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onTabTap(String tab) {
    final target = tab == '详情' ? 0 : (tab == '评论' ? 1 : 2);
    setState(() {
      _currentTab = tab;
      _pageController.animateToPage(
        target,
        duration: Duration(milliseconds: 300),
        curve: Curves.ease,
      );
    });
    if (tab == '影评') {
      _fetchScoreDetails();
      _fetchScoreReviews();
    }
  }

  Future<void> _fetchAverageScore() async {
    if (!mounted) return;
    setState(() {
      _isLoadingScore = true;
    });
    try {
      final result = await MobileApi.instance.fetchScoreAverage(widget.vodId);
      appLog('评分接口返回: $result');
      double? avg;
      // Go /v1/score/average 返回 `score`；保留 average_score 兼容旧端点。
      final rawScore = (result['score'] ?? result['average_score']);
      if (rawScore != null) {
        final raw = rawScore;
        appLog('raw score: $raw, type: ${raw.runtimeType}');
        if (raw is num) {
          avg = raw.toDouble();
        } else if (raw is String) {
          avg = double.tryParse(raw);
        } else {
          avg = 0.0;
        }
      }
      if (!mounted) return;
      setState(() {
        _averageScore = avg;
        _isLoadingScore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _averageScore = null;
        _isLoadingScore = false;
      });
    }
  }

  /// 拉取评分详情（评分人数、总分、星级分布），与平均分一起用于影评页。
  Future<void> _fetchScoreDetails() async {
    if (!mounted || _isFetchingScoreDetails) return;
    _isFetchingScoreDetails = true;
    try {
      final result = await MobileApi.instance.fetchScoreDetails(widget.vodId);
      if (!mounted) return;
      final distribution = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
      final rawDistribution = result['distribution'];
      if (rawDistribution is List) {
        for (final item in rawDistribution) {
          if (item is! Map) continue;
          final star = int.tryParse(item['star']?.toString() ?? '') ?? 0;
          final count = int.tryParse(item['count']?.toString() ?? '') ?? 0;
          if (distribution.containsKey(star)) distribution[star] = count;
        }
      }
      setState(() {
        final rawScore = result['score'] ?? result['vod_score'];
        if (rawScore is num) {
          _averageScore = rawScore.toDouble();
        } else if (rawScore != null) {
          _averageScore = double.tryParse(rawScore.toString()) ?? _averageScore;
        }
        var scoreNum = int.tryParse(result['score_num']?.toString() ?? '') ?? 0;
        final distSum = distribution.values.fold<int>(0, (a, b) => a + b);
        // 防止后端历史脏数据：无真实分布记录时不显示虚假“xx人评分”
        if (distSum <= 0) {
          scoreNum = 0;
          _averageScore = 0.0;
        } else if (scoreNum <= 0) {
          scoreNum = distSum;
        }
        _scoreNum = scoreNum;
        _scoreDistribution = distribution;
      });
    } catch (e) {
      appLog('获取评分详情失败: $e');
    } finally {
      _isFetchingScoreDetails = false;
    }
  }

  /// 拉取影评列表。只有带评分的评论才会返回。
  Future<void> _fetchScoreReviews() async {
    if (!mounted || _isLoadingReviews) return;
    setState(() => _isLoadingReviews = true);
    try {
      final page = await MobileApi.instance.fetchReviews(
        widget.vodId,
        limit: 50,
      );
      if (!mounted) return;
      setState(() => _reviewList = page.items);
    } catch (e) {
      appLog('获取影评列表失败: $e');
    } finally {
      if (mounted) setState(() => _isLoadingReviews = false);
    }
  }

  /// 影评点赞（不支持子回复）
  Future<void> _likeReview(int index) async {
    if (index < 0 || index >= _reviewList.length) return;
    final item = _reviewList[index];
    if (item is! Map) return;
    final reviewId = int.tryParse(item['review_id']?.toString() ?? '') ?? 0;
    if (reviewId <= 0 || _likedReviewIds.contains(reviewId)) return;
    if (UserStore().user == null) {
      Navigator.of(context).push(GlassPageRoute(page: const LoginPage()));
      return;
    }
    try {
      await MobileApi.instance.likeReview(reviewId: reviewId, like: true);
      if (!mounted) return;
      setState(() {
        _likedReviewIds.add(reviewId);
        final updated = Map<String, dynamic>.from(item);
        updated['liked'] = true;
        updated['up_count'] =
            (int.tryParse(updated['up_count']?.toString() ?? '') ?? 0) + 1;
        _reviewList[index] = updated;
      });
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message.contains('已点赞') ? '你已经点赞过了' : '点赞失败: $message'),
        ),
      );
    }
  }

  /// 影评举报
  Future<void> _reportReview(int index) async {
    if (index < 0 || index >= _reviewList.length) return;
    final item = _reviewList[index];
    if (item is! Map) return;
    final reviewId = int.tryParse(item['review_id']?.toString() ?? '') ?? 0;
    if (reviewId <= 0 || _reportedReviewIds.contains(reviewId)) return;
    if (UserStore().user == null) {
      Navigator.of(context).push(GlassPageRoute(page: const LoginPage()));
      return;
    }
    try {
      await _apiManager.reportScoreReview(reviewId);
      if (!mounted) return;
      setState(() {
        _reportedReviewIds.add(reviewId);
        final updated = Map<String, dynamic>.from(item);
        updated['reported'] = true;
        updated['report_count'] =
            (int.tryParse(updated['report_count']?.toString() ?? '') ?? 0) + 1;
        _reviewList[index] = updated;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('举报已提交')));
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message.contains('已举报') ? '你已经举报过了' : '举报失败: $message'),
        ),
      );
    }
  }

  /// 提交影评评分。后端 /v1/score/add 使用 1-10 分，前端按 5 星（半星）展示。
  Future<bool> _submitScore() async {
    if (_isSubmittingScore) return false;
    if (UserStore().user == null) {
      Navigator.of(context).push(GlassPageRoute(page: const LoginPage()));
      return false;
    }
    if (_myScore < 1) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先选择评分（1-5星）')));
      return false;
    }
    setState(() => _isSubmittingScore = true);
    try {
      final review = _reviewController.text.trim();
      await MobileApi.instance.submitScoreResult(
        vodId: widget.vodId,
        score: _myScore,
        content: review.isEmpty ? null : review,
      );
      if (!mounted) return false;
      await _fetchScoreDetails();
      await _fetchScoreReviews();
      setState(() {
        _hasRated = true;
        _reviewController.clear();
      });
      _reviewFocusNode.unfocus();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('评分成功，感谢你的影评')));
      }
      return true;
    } catch (e) {
      if (!mounted) return false;
      final message = e.toString().replaceFirst('Exception: ', '');
      final already = message.contains('已评分');
      if (already) {
        setState(() => _hasRated = true);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(already ? '你已经评分过了' : '评分失败: $message')),
      );
      return already;
    } finally {
      if (mounted) setState(() => _isSubmittingScore = false);
    }
  }

  /// 静态星级展示。[score] 使用 5 分制。
  Widget _buildRatingStars(
    double score, {
    double size = 20,
    Color color = Colors.amber,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final diff = score - index;
        final icon = diff >= 0.75
            ? Icons.star
            : (diff >= 0.25 ? Icons.star_half : Icons.star_border);
        return Padding(
          padding: EdgeInsets.only(right: index == 4 ? 0 : 1),
          child: Icon(icon, size: size, color: color),
        );
      }),
    );
  }

  /// 影评页：评分汇总 + 星级分布 + 影评列表 + 底部输入框。
  Widget _buildReviews() {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              _buildReviewSummaryCard(),
              const SizedBox(height: 16),
              if (_isLoadingReviews)
                Center(
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
                  ),
                )
              else if (_reviewList.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    '暂无影评，快来写下第一条吧',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: _secondaryTextColor),
                  ),
                )
              else
                ..._reviewList.asMap().entries.map(
                  (entry) => _buildReviewItem(entry.value, entry.key),
                ),
            ],
          ),
        ),
        _buildReviewInputBar(),
      ],
    );
  }

  /// 左上小分数 + 分数下星星 + 星星下人数；右侧五星到一星星级展示。
  Widget _buildReviewSummaryCard() {
    final double avg = _averageScore ?? 0.0;
    return GlassContainer(
      padding: const EdgeInsets.all(16),
      borderRadius: 14,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  avg > 0 ? avg.toStringAsFixed(1) : '0.0',
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 8),
                _buildRatingStars(avg / 2.0, size: 14),
                const SizedBox(height: 6),
                Text(
                  _scoreNum > 0 ? '$_scoreNum 人评分' : '暂无评分',
                  style: TextStyle(fontSize: 12, color: _secondaryTextColor),
                ),
              ],
            ),
          ),
          Container(width: 1, height: 72, color: Colors.grey.shade300),
          const SizedBox(width: 14),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var star = 5; star >= 1; star--)
                  _buildReviewDistributionRow(star),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewDistributionRow(int star) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: List.generate(5, (index) {
          final filled = index < star;
          return Padding(
            padding: EdgeInsets.only(right: index == 4 ? 0 : 1),
            child: Icon(
              filled ? Icons.star_rounded : Icons.star_border_rounded,
              size: 14,
              color: filled ? Colors.amber : Colors.grey.shade400,
            ),
          );
        }),
      ),
    );
  }

  /// 单条影评：用户名、时间、分数、内容、点赞、举报；不提供子回复。
  Widget _buildReviewItem(dynamic review, int index) {
    final item = review is Map ? review : <String, dynamic>{};
    final reviewId = int.tryParse(item['review_id']?.toString() ?? '') ?? 0;
    final userName = (item['user_name'] ?? '匿名用户').toString();
    final score = int.tryParse(item['score']?.toString() ?? '') ?? 0;
    final content = (item['content'] ?? '').toString();
    final time = _formatCommentTime(item['create_time'] ?? 0);
    final liked =
        reviewId > 0 &&
        (_likedReviewIds.contains(reviewId) || item['liked'] == true);
    final reported =
        reviewId > 0 &&
        (_reportedReviewIds.contains(reviewId) || item['reported'] == true);
    final upCount = int.tryParse(item['up_count']?.toString() ?? '') ?? 0;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Builder(
                builder: (context) {
                  final portrait =
                      (item['user_portrait'] ??
                              item['avatar'] ??
                              item['user_avatar'] ??
                              '')
                          .toString();
                  final has =
                      portrait.isNotEmpty &&
                      portrait != 'null' &&
                      (portrait.startsWith('http://') ||
                          portrait.startsWith('https://'));
                  return CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.grey.withValues(alpha: 0.18),
                    backgroundImage: has
                        ? CachedNetworkImageProvider(portrait)
                        : null,
                    child: has ? null : const Icon(Icons.person, size: 16),
                  );
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      userName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    _buildRatingStars(score / 2.0, size: 12),
                  ],
                ),
              ),
              Text(
                time,
                style: TextStyle(fontSize: 11, color: _secondaryTextColor),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(content, style: const TextStyle(fontSize: 14, height: 1.4)),
          const SizedBox(height: 4),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => _likeReview(index),
                icon: Icon(
                  liked ? Icons.thumb_up : Icons.thumb_up_alt_outlined,
                  size: 16,
                  color: liked ? _primaryColor : _secondaryTextColor,
                ),
                label: Text(
                  '$upCount',
                  style: TextStyle(
                    fontSize: 12,
                    color: liked ? _primaryColor : _secondaryTextColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openReviewSheet() async {
    if (_hasRated) return;
    _reviewFocusNode.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        var submitting = false;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final bottomInset = MediaQuery.of(context).viewInsets.bottom;
            final text = _reviewController.text;
            final canSend = !submitting && _myScore > 0;
            return Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF1E2230)
                      : Colors.white,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '发表影评',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                        Center(
                          child: Text(
                            _myScore > 0
                                ? '${_myScore.toStringAsFixed(1)} 分'
                                : '轻触星星打分',
                            style: TextStyle(
                              fontSize: 13,
                              color: _secondaryTextColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (index) {
                            final diff = _myScore / 2.0 - index;
                            final icon = diff >= 0.75
                                ? Icons.star
                                : (diff >= 0.25
                                      ? Icons.star_half
                                      : Icons.star_border);
                            return SizedBox(
                              width: 40,
                              height: 40,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Icon(icon, size: 34, color: Colors.amber),
                                  Positioned.fill(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              setState(
                                                () =>
                                                    _myScore = index * 2.0 + 1,
                                              );
                                              setSheetState(() {});
                                            },
                                          ),
                                        ),
                                        Expanded(
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              setState(
                                                () =>
                                                    _myScore = index * 2.0 + 2,
                                              );
                                              setSheetState(() {});
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _reviewController,
                          maxLines: 4,
                          minLines: 4,
                          maxLength: 200,
                          onChanged: (_) {
                            setState(() {});
                            setSheetState(() {});
                          },
                          decoration: InputDecoration(
                            hintText: '发表你的看法，给这部剧打个分吧～',
                            filled: true,
                            fillColor:
                                Theme.of(context).brightness == Brightness.dark
                                ? Colors.white.withValues(alpha: 0.06)
                                : const Color(0xFFF6F7FA),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.all(14),
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Spacer(),
                            Text(
                              '${text.characters.length}/200',
                              style: TextStyle(
                                fontSize: 12,
                                color: _secondaryTextColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton(
                              onPressed: canSend
                                  ? () async {
                                      setSheetState(() => submitting = true);
                                      final ok = await _submitScore();
                                      if (!context.mounted) return;
                                      if (!ok) {
                                        setSheetState(() => submitting = false);
                                        return;
                                      }
                                      final navigator = Navigator.of(context);
                                      if (navigator.canPop()) {
                                        navigator.pop();
                                      }
                                    }
                                  : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primaryColor,
                                disabledBackgroundColor: _primaryColor
                                    .withValues(alpha: 0.35),
                                foregroundColor: Colors.white,
                                disabledForegroundColor: Colors.white
                                    .withValues(alpha: 0.9),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 22,
                                  vertical: 10,
                                ),
                              ),
                              child: submitting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('发送'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    if (mounted) setState(() {});
  }

  /// 底部影评输入入口：点击后弹出半屏评价弹窗。
  Widget _buildReviewInputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: _hasRated ? null : _openReviewSheet,
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white.withValues(alpha: 0.06)
                        : const Color(0xFFF6F7FA),
                    borderRadius: BorderRadius.circular(21),
                  ),
                  child: Text(
                    _hasRated ? '你已评分' : '发表你的看法，给这部剧打个分吧～',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: _secondaryTextColor),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _hasRated ? null : _openReviewSheet,
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Text(_hasRated ? '已评分' : '评分'),
            ),
          ],
        ),
      ),
    );
  }

  // 构建标签按钮（修复缺失）
  Widget _buildTabButton(String label, int tabIndex) {
    bool isSelected = (_tabIndicatorPosition.round() == tabIndex);
    double baseFontSize = 16;
    double selectedFontSize = baseFontSize + 4;

    return GestureDetector(
      onTap: () => _onTabTap(label),
      child: Container(
        height: 40,
        padding: EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(
                  begin: baseFontSize,
                  end: isSelected ? selectedFontSize : baseFontSize,
                ),
                duration: Duration(milliseconds: 180),
                curve: Curves.ease,
                builder: (context, value, child) {
                  return Text(
                    label,
                    style: TextStyle(
                      color: isSelected ? _primaryColor : _secondaryTextColor,
                      fontSize: value,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  );
                },
              ),
            ),
            // 指示器
            AnimatedContainer(
              duration: Duration(milliseconds: 100),
              curve: Curves.ease,
              margin: EdgeInsets.only(bottom: 0),
              height: 3,
              width: _tabIndicatorPosition == tabIndex
                  ? 32
                  : (_tabIndicatorPosition - tabIndex).abs() < 1
                  ? 32 * (1 - (_tabIndicatorPosition - tabIndex).abs())
                  : 0,
              decoration: BoxDecoration(
                color: isSelected ? _primaryColor : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getBatteryIcon() {
    if (_batteryState == BatteryState.charging) return AppIcons.batteryCharging;
    if (_batteryLevel < 10) return AppIcons.batteryEmpty;
    if (_batteryLevel < 40) return AppIcons.batteryLow;
    if (_batteryLevel < 70) return AppIcons.batteryMedium;
    if (_batteryLevel < 90) return AppIcons.batteryHigh;
    return AppIcons.batteryFull;
  }

  Future<void> _fetchWatchingCount() async {
    if (_videoDetail == null) return;
    final vodId = _videoDetail?['vod_id'];
    if (vodId == null) return;
    try {
      final count = await _apiManager.getWatchingCount(
        int.tryParse(vodId.toString()) ?? 0,
      );
      appLog('watching_count接口返回: $count');
      if (mounted) {
        setState(() {
          _watchingCount = count;
        });
      }
    } catch (e) {
      appLog('watching_count接口异常: $e');
    }
  }

  // ========== 新增：下载弹窗 ========== //
  void _showDownloadSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return _buildDownloadSheet();
      },
    );
  }

  Widget _buildDownloadSheet() {
    bool isReverse = false; // 方法内变量保证状态持久
    return StatefulBuilder(
      builder: (context, setState) {
        List<Map<String, String>> episodeList = [];
        if (_currentPlayFromIndex < _playUrlsList.length) {
          episodeList = List<Map<String, String>>.from(
            _playUrlsList[_currentPlayFromIndex],
          );
          if (isReverse) episodeList = episodeList.reversed.toList();
        }
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF1E2238)
                : kGlassSurfaceLight,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 顶部栏
                Padding(
                  padding: const EdgeInsets.only(
                    left: 20,
                    right: 8,
                    top: 16,
                    bottom: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '下载',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            isReverse = !isReverse;
                          });
                        },
                        child: Row(
                          children: [
                            Icon(
                              isReverse
                                  ? Icons.arrow_downward
                                  : Icons.arrow_upward,
                              color: Colors.black54,
                              size: 20,
                            ),
                            SizedBox(width: 2),
                            Text(
                              isReverse ? '倒序' : '正序',
                              style: TextStyle(
                                color: Colors.black54,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 8),
                      Container(
                        margin: EdgeInsets.only(right: 4),
                        child: GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: Colors.grey[200],
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.close,
                              color: Colors.black54,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // 集数网格
                Container(
                  constraints: BoxConstraints(
                    maxHeight:
                        MediaQuery.of(context).size.height -
                        _playerHeight -
                        180,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 0,
                  ),
                  child: Scrollbar(
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: ClampingScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: Responsive.gridCount(context),
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 2.6,
                      ),
                      itemCount: episodeList.length,
                      itemBuilder: (context, index) {
                        final episode = episodeList[index];
                        return GestureDetector(
                          onTap: () async {
                            final episodeName =
                                episode['name'] ?? '第${index + 1}集';
                            final rawUrl = episode['url'] ?? '';
                            final playFrom =
                                _playFromList[_currentPlayFromIndex];
                            final vodName =
                                _videoDetail?['vod_name']?.toString() ?? '';
                            final vodId =
                                _videoDetail?['vod_id']?.toString() ?? '';
                            final vodPic =
                                _videoDetail?['vod_pic']?.toString() ?? '';
                            String url = rawUrl;
                            Map<String, String> headers = <String, String>{};

                            _showDownloadOverlay('正在添加到下载中', loading: true);
                            try {
                              final allowDownload = await AdsManager.instance
                                  .maybeShowDownloadRewardAd();
                              if (!allowDownload) {
                                _hideDownloadOverlay(
                                  text: '请先观看激励视频后再下载',
                                  error: true,
                                );
                                return;
                              }
                              // 直连源不走解析，减少等待
                              if (_isDirectMediaUrl(rawUrl)) {
                                url = rawUrl;
                              } else {
                                final result = await _resolvePlayUrl(
                                  rawUrl,
                                  playFrom,
                                );
                                url = (result['url'] ?? rawUrl).toString();
                                headers = Map<String, String>.from(
                                  result['headers'] as Map? ??
                                      const <String, String>{},
                                );
                              }
                              final isM3u8 = url
                                  .toLowerCase()
                                  .split('?')
                                  .first
                                  .endsWith('.m3u8');
                              DownloadManager().addTask(
                                DownloadTask(
                                  vodId: vodId,
                                  vodName: vodName,
                                  vodPic: vodPic,
                                  url: url,
                                  referer: headers['Referer'] ?? '',
                                  episode: episodeName,
                                  forceFormat: _downloadFormatForUrl(url),
                                  isM3U8: isM3u8,
                                  headers: Map<String, String>.from(headers),
                                  mid: widget.mid,
                                  contentType: widget.mid == 13
                                      ? 'drama'
                                      : (widget.mid == 12
                                            ? 'comic'
                                            : (widget.mid == 2
                                                  ? 'novel'
                                                  : 'video')),
                                ),
                              );
                              _hideDownloadOverlay(text: '添加成功', success: true);
                            } catch (e) {
                              _hideDownloadOverlay(
                                text: '添加失败：$e',
                                error: true,
                              );
                            }
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              episode['name'] ?? '第${index + 1}集',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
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
                            await _downloadAllEpisodes(episodeList);
                          },
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '全部下载',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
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
                            final navigator = Navigator.of(context);
                            navigator.pop();
                            navigator.pushSafe(
                              GlassPageRoute(page: const DownloadPage()),
                            );
                          },
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '查看下载页',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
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

  Future<void> _downloadAllEpisodes(
    List<Map<String, String>> episodeList,
  ) async {
    if (episodeList.isEmpty) return;
    final allowDownload = await AdsManager.instance.maybeShowDownloadRewardAd();
    if (!allowDownload) {
      _showDownloadOverlay('请先观看激励视频后再下载', error: true);
      return;
    }

    _showDownloadOverlay('正在添加全部下载...', loading: true);
    final vodName = _videoDetail?['vod_name']?.toString() ?? '';
    final vodId = _videoDetail?['vod_id']?.toString() ?? '';
    final vodPic = _videoDetail?['vod_pic']?.toString() ?? '';
    final playFrom =
        (_currentPlayFromIndex >= 0 &&
            _currentPlayFromIndex < _playFromList.length)
        ? _playFromList[_currentPlayFromIndex]
        : '';
    final contentType = widget.mid == 13
        ? 'drama'
        : (widget.mid == 12 ? 'comic' : (widget.mid == 2 ? 'novel' : 'video'));

    var added = 0;
    var failed = 0;
    for (var i = 0; i < episodeList.length; i++) {
      final episode = episodeList[i];
      final episodeName = episode['name'] ?? '第${i + 1}集';
      final rawUrl = (episode['url'] ?? '').toString();
      if (rawUrl.isEmpty) {
        failed++;
        continue;
      }
      try {
        String url = rawUrl;
        Map<String, String> headers = <String, String>{};
        if (!_isDirectMediaUrl(rawUrl)) {
          final result = await _resolvePlayUrl(rawUrl, playFrom);
          url = (result['url'] ?? rawUrl).toString();
          headers = Map<String, String>.from(
            result['headers'] as Map? ?? const <String, String>{},
          );
        }
        final isM3u8 = url.toLowerCase().split('?').first.endsWith('.m3u8');
        DownloadManager().addTask(
          DownloadTask(
            vodId: vodId,
            vodName: vodName,
            vodPic: vodPic,
            url: url,
            referer: headers['Referer'] ?? '',
            episode: episodeName,
            forceFormat: _downloadFormatForUrl(url),
            isM3U8: isM3u8,
            headers: Map<String, String>.from(headers),
            mid: widget.mid,
            contentType: contentType,
          ),
        );
        added++;
      } catch (_) {
        failed++;
      }
    }

    if (!mounted) return;
    if (failed == 0) {
      _hideDownloadOverlay(text: '已添加 $added 个下载任务', success: true);
    } else {
      _hideDownloadOverlay(
        text: '已添加 $added 个，失败 $failed 个',
        error: added == 0,
      );
    }
  }

  void _showDownloadOverlay(
    String text, {
    bool loading = false,
    bool success = false,
    bool error = false,
  }) {
    _downloadOverlayEntry?.remove();
    _downloadOverlayTimer?.cancel();
    _downloadOverlayEntry = OverlayEntry(
      builder: (context) {
        return Positioned(
          left: 0,
          bottom: 120, // 高度上移
          child: Material(
            color: Colors.transparent,
            child: AnimatedContainer(
              duration: Duration(milliseconds: 200),
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(8),
                  right: Radius.circular(22),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    text,
                    style: TextStyle(
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(width: 10),
                  if (loading)
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation(_primaryColor),
                      ),
                    ),
                  if (success)
                    Icon(Icons.check_circle, color: _primaryColor, size: 22),
                  if (error)
                    const Icon(Icons.error, color: Colors.red, size: 22),
                ],
              ),
            ),
          ),
        );
      },
    );
    Overlay.of(context).insert(_downloadOverlayEntry!);
  }

  void _hideDownloadOverlay({
    String? text,
    bool success = false,
    bool error = false,
  }) {
    _downloadOverlayEntry?.remove();
    _downloadOverlayEntry = null;
    if (text != null) {
      _downloadOverlayEntry = OverlayEntry(
        builder: (context) {
          return Positioned(
            left: 0,
            bottom: 120, // 高度上移0
            child: Material(
              color: Colors.transparent,
              child: AnimatedContainer(
                duration: Duration(milliseconds: 200),
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.horizontal(
                    left: Radius.circular(8),
                    right: Radius.circular(22),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      text,
                      style: TextStyle(
                        fontSize: 15,
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    SizedBox(width: 10),
                    if (success)
                      Icon(Icons.check_circle, color: _primaryColor, size: 22),
                  ],
                ),
              ),
            ),
          );
        },
      );
      Overlay.of(context).insert(_downloadOverlayEntry!);
      _downloadOverlayTimer = Timer(Duration(seconds: 3), () {
        _downloadOverlayEntry?.remove();
        _downloadOverlayEntry = null;
      });
    }
  }
}
// 下载引导3次重试0

/// 从 URL 路径中取扩展名作为本地文件后缀，不改写原始下载地址。
String _downloadFormatForUrl(String url) {
  final path =
      Uri.tryParse(url)?.path.toLowerCase() ??
      url.split('?').first.toLowerCase();
  for (final ext in _mediaFileExtensions) {
    if (path.endsWith(ext)) return ext.substring(1);
  }
  return '';
}

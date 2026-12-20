import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:volume_controller/volume_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:turnable_page/turnable_page.dart';

import '../core/app_config.dart';
import '../core/api/mobile_api.dart';
import '../reference/models/reading_ad_scheduler.dart';
import '../reference/ads/ads_config.dart';
import '../core/models/content_chapters.dart';
import '../core/models/json_utils.dart';
import '../core/navigation.dart';
import '../core/session.dart';
import 'login_page.dart';
import '../reference/models/ads_model.dart';
import '../reference/models/user_model.dart' as legacy_user;
import '../reference/services/download_manager.dart';
import '../reference/services/media_share.dart';

import 'dart:async';
import 'dart:convert';

import 'module_content_list.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

/// 小说列表。
class NovelPage extends StatefulWidget {
  const NovelPage({super.key, this.asTab = false});

  final bool asTab;

  @override
  State<NovelPage> createState() => _NovelPageState();
}

class _NovelPageState extends State<NovelPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true; // 开启保活，配合 PageView 使用

  @override
  void initState() {
    super.initState();
    // 首次进入页面时才触发初始化（懒加载）
    // _fetchData(); // 由子组件或上层决定是否在 initState 中预加载
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // 必须调用
    return ModuleContentList(
      title: '小说',
      mid: 2,
      asTab: widget.asTab,
      grid: true,
      showFeatured: false,
      onItemTap: (item) {
        final id = asInt(item['art_id'] ?? item['id']);
        if (id <= 0) return;
        openGlassPage(
          context,
          NovelReaderPage(
            artId: id,
            title: asString(item['art_name'] ?? item['name'] ?? '小说'),
            pic: asString(item['art_pic'] ?? item['pic'] ?? item['cover']),
          ),
        );
      },
    );
  }
}

/// 小说详情(简介 + 线路 + 章节列表)。
class NovelDetailPage extends StatefulWidget {
  const NovelDetailPage({
    super.key,
    required this.artId,
    required this.title,
    this.pic = '',
  });

  final int artId;
  final String title;
  final String pic;

  @override
  State<NovelDetailPage> createState() => _NovelDetailPageState();
}

class _NovelDetailPageState extends State<NovelDetailPage> {
  final _api = MobileApi.instance;
  Map<String, dynamic>? _detail;
  List<ContentChapterSource> _sources = const [];
  int _sourceIndex = 0;
  bool _loading = true;
  String? _error;
  bool _reversed = false;
  int _detailLoadGeneration = 0;

  List<ContentChapter> get _chapters => _sources.isEmpty
      ? const []
      : _sources[_sourceIndex.clamp(0, _sources.length - 1)].chapters;

  @override
  void initState() {
    unawaited(AdsManager.instance.showInterstitialAd());
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_detailLoadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.fetchNovelDetail(widget.artId),
        _api.fetchNovelChapters(widget.artId),
      ]);
      if (!mounted || generation != _detailLoadGeneration) return;
      final d = results[0] as dynamic;
      final c = results[1] as dynamic;
      final sources = parseChapterSources(
        c,
        fallbackUnit: '章',
        baseUrl: _api.baseUrl,
      );
      setState(() {
        _detail = d;
        _sources = sources;
        _sourceIndex = 0;
      });
    } catch (e) {
      if (!mounted || generation != _detailLoadGeneration) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted && generation == _detailLoadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  void _shareNovel() {
    showMediaShareSheet(
      context: context,
      title: _name,
      posterUrl: _api.imageUrl(_pic),
      shareUrl: '${_api.baseUrl}/v1/novel/detail?art_id=${widget.artId}',
    );
  }

  Future<void> _downloadNovel() async {
    if (!Session.instance.isLoggedIn) {
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoginPage()));
      return;
    }
    var added = 0;
    for (final chapter in _chapters) {
      if (chapter.url.trim().isEmpty) continue;
      DownloadManager().addAndStartTask(
        vodId: widget.artId.toString(),
        vodName: _name,
        vodPic: _pic,
        url: _api.resolveServerUrl(chapter.url),
        referer: '',
        episode: chapter.name,
        forceFormat: 'txt',
        mid: 2,
        contentType: 'novel',
      );
      added++;
    }
    if (mounted) {
      showGlassMessage(context, added == 0 ? '暂无可下载章节' : '已添加 $added 章到下载');
    }
  }

  String get _name =>
      asString(_detail?['art_name'] ?? _detail?['name'], widget.title);

  String get _author => asString(_detail?['art_author'] ?? _detail?['author']);

  String get _blurb => asString(
    _detail?['art_blurb'] ?? _detail?['blurb'] ?? _detail?['art_content'],
  );

  String get _pic => asString(_detail?['art_pic'] ?? _detail?['pic']);

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
            child: Row(
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  size: 40,
                  iconSize: 18,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                GlassIconButton(
                  icon: Icons.download_rounded,
                  size: 40,
                  iconSize: 18,
                  tooltip: '下载',
                  onTap: _downloadNovel,
                ),
                GlassIconButton(
                  icon: Icons.share_rounded,
                  size: 40,
                  iconSize: 18,
                  tooltip: '分享',
                  onTap: _shareNovel,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: GlassPalette.ink,
                    ),
                  ),
                ),
                GlassIconButton(
                  icon: Icons.swap_vert_rounded,
                  size: 40,
                  iconSize: 18,
                  tooltip: '倒序',
                  onTap: () => setState(() => _reversed = !_reversed),
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const GlassLoading();
    if (_error != null) {
      return GlassErrorView(message: _error!, onRetry: _load);
    }
    final chapters = _reversed ? _chapters.reversed.toList() : _chapters;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
      children: [
        _buildHeader(),
        const SizedBox(height: 12),
        AdsManager.instance.bannerAdWidget(),
        const SizedBox(height: 8),
        AdsManager.instance.patchAdWidget(
          viewWidth: MediaQuery.of(context).size.width - 36,
          viewHeight: 180,
        ),
        if (_sources.length > 1) ...[
          const SizedBox(height: 14),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _sources.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final source = _sources[index];
                return GlassPill(
                  label: source.label,
                  selected: index == _sourceIndex,
                  onTap: () => setState(() => _sourceIndex = index),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Text(
              '目录 · ${_chapters.length} 章',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: GlassPalette.ink,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _chapters.isEmpty ? null : () => _openReader(0),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('开始阅读'),
            ),
          ],
        ),
        if (chapters.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: GlassEmpty(message: '暂无章节'),
          )
        else
          for (var i = 0; i < chapters.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LiquidGlass(
                radius: GlassPalette.radiusSm,
                blur: 10,
                padding: EdgeInsets.zero,
                child: ListTile(
                  title: Text(
                    chapters[i].name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: GlassPalette.ink,
                    ),
                  ),

                  onTap: () => _openReader(_reverseIndex(i)),
                ),
              ),
            ),
      ],
    );
  }

  int _reverseIndex(int displayIndex) =>
      _reversed ? _chapters.length - 1 - displayIndex : displayIndex;

  void _openReader(int index) {
    if (index < 0 || index >= _chapters.length) return;
    // 不在打开时写入 0 进度，避免覆盖已有阅读进度；阅读器内会按实际进度保存。
    openGlassPage(
      context,
      NovelReaderPage(
        title: _name,
        sources: _sources,
        sourceIndex: _sourceIndex,
        initialIndex: index,
        artId: widget.artId,
      ),
    );
  }

  Widget _buildHeader() {
    if (_detail == null) return const SizedBox.shrink();
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 14,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 82,
              height: 110,
              child: _pic.isEmpty
                  ? const ColoredBox(
                      color: GlassPalette.glassFillStrong,
                      child: Icon(
                        Icons.menu_book_rounded,
                        color: GlassPalette.inkFaint,
                      ),
                    )
                  : CachedNetworkImage(
                      imageUrl: _api.imageUrl(_pic),
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) =>
                          const ColoredBox(color: GlassPalette.glassFillStrong),
                    ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: GlassPalette.ink,
                  ),
                ),
                if (_author.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '作者：$_author',
                    style: const TextStyle(
                      fontSize: 12,
                      color: GlassPalette.accent,
                    ),
                  ),
                ],
                if (_blurb.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _blurb.replaceAll(RegExp(r'<[^>]+>'), ''),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: GlassPalette.inkSoft,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _ReaderBgMode { day, night, custom }

enum _ReaderTurnMode { simulation, cover, slide, vertical }

class NovelReaderPage extends StatefulWidget {
  const NovelReaderPage({
    super.key,
    required this.artId,
    required this.title,
    this.pic = '',
    this.sources = const [],
    this.sourceIndex = 0,
    this.initialIndex = 0,
    this.initialProgress = 0.0,
  });

  final int artId;
  final String title;
  final String pic;
  final List<ContentChapterSource> sources;
  final int sourceIndex;
  final int initialIndex;
  final double initialProgress;

  @override
  State<NovelReaderPage> createState() => _NovelReaderPageState();
}

class _NovelReaderPageState extends State<NovelReaderPage> {
  final _api = MobileApi.instance;
  static const MethodChannel _mediaChannel = MethodChannel('idsfun/volume_key');
  final ScrollController _scrollController = ScrollController();
  PageController? _pageController;
  final PageFlipController _turnableController = PageFlipController();

  List<ContentChapterSource> _sources = const [];
  int _sourceIndex = 0;
  int _currentIndex = 0;
  double _chapterProgress = 0.0;
  double? _dragChapterProgress; // 拖动时暂存，松手再跳转
  bool _initialProgressApplied = false;
  // 是否已根据 _chapterProgress 计算出章内目标页（需等真实章节页就绪后）。
  bool _restoreTargetComputed = false;
  bool _loadingDetail = true;
  String _detailPic = '';
  String? _error;
  int _detailGeneration = 0;

  bool _overlayVisible = false;
  bool _favorite = false;
  bool _favoriteBusy = false;
  bool _sourceSwitching = false;

  double _fontSize = 18;
  _ReaderBgMode _bgMode = _ReaderBgMode.day;
  Color _customBg = const Color(0xFFF7F4EC);
  _ReaderTurnMode _turnMode = _ReaderTurnMode.simulation;
  int _flatPageIndex = 0;
  int _currentPageInChapter = 0;
  List<Map<String, dynamic>> _flatPages = const [];
  int? _pendingGoToChapterEnd;
  double? _savedVolume; // 翻页基线音量
  double? _restoreVolume; // 真实系统音量（退出/菜单时恢复）
  final Map<String, Widget> _pageWidgetCache = <String, Widget>{};
  bool _volumeKeyHandling = false;
  bool _volumeKeyPaging = true;
  DateTime _lastVolumeTurnAt = DateTime.fromMillisecondsSinceEpoch(0);
  // 分页/翻页缓存，避免每次 build 重算导致卡顿
  int _paginationVersion = 0;
  Size? _lastPaginateSize;
  double? _lastPaginateFontSize;
  double? _lastPaginateTextScale;
  int _lastPaginationVersion = -1;

  final Map<int, String> _contentCache = {};
  final Set<int> _loadingChapters = {};
  final Map<int, GlobalKey> _chapterKeys = {};

  late final ReadingAdScheduler _adScheduler = ReadingAdScheduler(
    chapterInterval: AdsConfig.adNovelChapterInterval,
    minIntervalSeconds: AdsConfig.adReadMinIntervalSeconds,
    maxPerSession: AdsConfig.adReadMaxPerSession,
  );

  List<ContentChapter> get _chapters => _sources.isEmpty
      ? const []
      : _sources[_sourceIndex.clamp(0, _sources.length - 1)].chapters;

  @override
  void initState() {
    super.initState();
    _sources = widget.sources;
    _sourceIndex = widget.sourceIndex;
    _currentIndex = widget.initialIndex;
    _chapterProgress = widget.initialProgress.clamp(0.0, 1.0);
    _detailPic = widget.pic;
    final hasExplicitProgress = widget.initialProgress > 0;
    final hasExplicitChapter = widget.initialIndex > 0;
    if (widget.sources.isEmpty && !hasExplicitProgress) {
      for (final h in legacy_user.UserStore().watchHistory) {
        if (h.mid == AppConfig.novelMid &&
            h.videoId == widget.artId.toString()) {
          _currentIndex = h.episodeIndex;
          _chapterProgress = (h.positionSeconds / 1000.0).clamp(0.0, 1.0);
          break;
        }
      }
      // 启动期异步加载历史的竞态兜底（章节已知但进度缺失时也补进度）
      unawaited(
        legacy_user.UserStore().loadWatchHistory().then((_) {
          if (!mounted) return;
          if (_chapterProgress > 0.01) return;
          for (final h in legacy_user.UserStore().watchHistory) {
            if (h.mid == AppConfig.novelMid &&
                h.videoId == widget.artId.toString()) {
              final sameChapter =
                  _currentIndex == h.episodeIndex || _currentIndex == 0;
              if (!sameChapter && hasExplicitChapter) continue;
              setState(() {
                _currentIndex = h.episodeIndex;
                _chapterProgress = (h.positionSeconds / 1000.0).clamp(0.0, 1.0);
              });
              break;
            }
          }
        }),
      );
    }
    _enterImmersive();
    try {
      WakelockPlus.enable();
    } catch (_) {}
    _scrollController.addListener(_onScroll);
    _mediaChannel.setMethodCallHandler(_handleNativeVolumeKey);
    HardwareKeyboard.instance.addHandler(_handleVolumeKey);
    VolumeController.instance.showSystemUI = false;
    VolumeController.instance.addListener(
      _onVolumeChanged,
      fetchInitialVolume: true,
    );
    unawaited(_captureSystemVolume());
    _loadTurnMode();
    _bootstrap();
    unawaited(_syncNativeVolumeKeyPaging());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncNativeVolumeKeyPaging();
    });
  }

  bool get _canUseVolumeKeyPaging => _volumeKeyPaging && !_overlayVisible;

  Future<void> _syncNativeVolumeKeyPaging() async {
    try {
      await _mediaChannel.invokeMethod(
        'setVolumeKeyPagingEnabled',
        _canUseVolumeKeyPaging,
      );
    } catch (_) {}
  }

  Future<void> _handleNativeVolumeKey(MethodCall call) async {
    if (!_canUseVolumeKeyPaging || !mounted) return;
    if (call.method == 'onVolumeDown') {
      _volumeTurn(next: true);
    } else if (call.method == 'onVolumeUp') {
      _volumeTurn(next: false);
    }
  }

  bool _handleVolumeKey(KeyEvent event) {
    if (!_canUseVolumeKeyPaging) return false;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.audioVolumeUp &&
        key != LogicalKeyboardKey.audioVolumeDown)
      return false;
    _suppressVolumeChange();
    _volumeTurn(next: key == LogicalKeyboardKey.audioVolumeDown);
    return true;
  }

  void _onVolumeChanged(double v) {
    if (!mounted || !_canUseVolumeKeyPaging) {
      _savedVolume = v;
      _restoreVolume ??= v;
      return;
    }
    final saved = _savedVolume;
    if (saved == null) {
      _savedVolume = v;
      _restoreVolume ??= v;
      return;
    }
    if (_volumeKeyHandling) return;
    if ((v - saved).abs() < 0.001) return;
    final next = v < saved; // 音量- 下一页，音量+ 上一页
    // 立即恢复系统音量，避免实际音量被改动
    _volumeKeyHandling = true;
    VolumeController.instance.setVolume(saved);
    Future.delayed(const Duration(milliseconds: 120), () {
      if (mounted) _volumeKeyHandling = false;
    });
    _volumeTurn(next: next);
  }

  Future<void> _captureSystemVolume() async {
    try {
      final v = await VolumeController.instance.getVolume();
      if (!mounted) return;
      _restoreVolume ??= v;
      var baseline = v;
      if (baseline <= 0.05 || baseline >= 0.95) {
        baseline = 0.5;
        _volumeKeyHandling = true;
        await VolumeController.instance.setVolume(baseline);
        Future.delayed(const Duration(milliseconds: 120), () {
          if (mounted) _volumeKeyHandling = false;
        });
      }
      _savedVolume = baseline;
    } catch (_) {}
  }

  Future<void> _restoreSystemVolume() async {
    final restore = _restoreVolume ?? _savedVolume;
    if (restore == null) return;
    try {
      _volumeKeyHandling = true;
      await VolumeController.instance.setVolume(restore);
      Future.delayed(const Duration(milliseconds: 120), () {
        if (mounted) _volumeKeyHandling = false;
      });
    } catch (_) {}
  }

  void _volumeTurn({required bool next}) {
    if (!_canUseVolumeKeyPaging) return;
    final now = DateTime.now();
    if (now.difference(_lastVolumeTurnAt).inMilliseconds < 300) return;
    _lastVolumeTurnAt = now;
    if (_turnMode == _ReaderTurnMode.vertical) {
      if (_scrollController.hasClients) {
        final delta = _scrollController.position.viewportDimension * 0.85;
        final target = (_scrollController.offset + (next ? delta : -delta))
            .clamp(0.0, _scrollController.position.maxScrollExtent);
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    } else {
      final page = _flatPageIndex;
      if (next) {
        if (page < _flatPages.length - 1) {
          _goToFlatPage(page + 1, animate: true);
        } else if (_currentIndex < _chapters.length - 1) {
          _goChapter(1);
        }
      } else {
        if (page > 0) {
          _goToFlatPage(page - 1, animate: true);
        } else if (_currentIndex > 0) {
          final prev = _currentIndex - 1;
          final target = _flatPages.lastIndexWhere((p) => p['chapter'] == prev);
          if (target >= 0) {
            _goToFlatPage(target, animate: true);
          } else {
            _pendingGoToChapterEnd = prev;
            _ensureChapterLoaded(prev);
            _scrollToChapter(prev, jump: false, resetProgress: false);
          }
        }
      }
    }
  }

  void _suppressVolumeChange() {
    if (_volumeKeyHandling) return;
    _volumeKeyHandling = true;
    final restore = _savedVolume;
    if (restore != null) {
      VolumeController.instance.setVolume(restore);
    } else {
      VolumeController.instance
          .getVolume()
          .then((v) {
            _savedVolume = v;
            VolumeController.instance.setVolume(v);
          })
          .catchError((_) {});
    }
    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) _volumeKeyHandling = false;
    });
  }

  @override
  void dispose() {
    try {
      _mediaChannel.setMethodCallHandler(null);
      _mediaChannel.invokeMethod('setVolumeKeyPagingEnabled', false);
    } catch (_) {}
    final restore = _restoreVolume ?? _savedVolume;
    if (restore != null) {
      try {
        VolumeController.instance.setVolume(restore);
      } catch (_) {}
    }
    HardwareKeyboard.instance.removeHandler(_handleVolumeKey);
    VolumeController.instance.removeListener();
    // 仅在确有阅读进度时保存，避免 dispose 时把 0 进度覆盖已有记录
    if (_chapterProgress > 0.01) {
      _saveHistory(_currentIndex);
    }
    try {
      WakelockPlus.disable();
    } catch (_) {}
    _exitImmersive();
    _pageController?.dispose();
    _turnableController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  static const _kTurnModeKey = 'novel_turn_mode';
  static const _kVolumeKeyPagingKey = 'novel_volume_key_paging';
  static const _kKeepScreenOnKey = 'novel_keep_screen_on';
  static const _kFontSizeKey = 'novel_font_size';
  static const _kBgModeKey = 'novel_bg_mode';
  static const _kLoadError = '__NOVEL_LOAD_ERROR__';
  bool _keepScreenOn = true;

  Future<void> _loadTurnMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString(_kTurnModeKey);
      final vk = prefs.getBool(_kVolumeKeyPagingKey);
      final keepOn = prefs.getBool(_kKeepScreenOnKey);
      final fontSize = prefs.getDouble(_kFontSizeKey);
      final bgModeName = prefs.getString(_kBgModeKey);
      if (!mounted) return;
      final mode = v == null
          ? null
          : _ReaderTurnMode.values.where((e) => e.name == v).firstOrNull;
      final nextVolume = vk ?? _volumeKeyPaging;
      final nextKeepOn = keepOn ?? _keepScreenOn;
      final nextFont = (fontSize ?? _fontSize).clamp(14.0, 30.0);
      final nextBg = bgModeName == null
          ? _bgMode
          : _ReaderBgMode.values
                    .where((e) => e.name == bgModeName)
                    .firstOrNull ??
                _bgMode;
      final modeChanged =
          (mode != null && mode != _turnMode) ||
          nextVolume != _volumeKeyPaging ||
          (fontSize != null && (nextFont - _fontSize).abs() > 0.01) ||
          nextBg != _bgMode ||
          nextKeepOn != _keepScreenOn;
      if (modeChanged) {
        _pageController?.dispose();
        _pageController = null;
        _flatPageIndex = 0;
        _markPaginationDirty();
        _flatPages = const [];
        _lastPaginationVersion = -1;
        setState(() {
          if (mode != null) _turnMode = mode;
          _volumeKeyPaging = nextVolume;
          _keepScreenOn = nextKeepOn;
          _fontSize = nextFont;
          _bgMode = nextBg;
        });
      }
      _applyKeepScreenOn();
      if (mounted) _syncNativeVolumeKeyPaging();
    } catch (_) {}
  }

  void _applyKeepScreenOn() {
    try {
      if (_keepScreenOn) {
        WakelockPlus.enable();
      } else {
        WakelockPlus.disable();
      }
    } catch (_) {}
  }

  Future<void> _saveReaderPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kTurnModeKey, _turnMode.name);
      await prefs.setBool(_kVolumeKeyPagingKey, _volumeKeyPaging);
      await prefs.setBool(_kKeepScreenOnKey, _keepScreenOn);
      await prefs.setDouble(_kFontSizeKey, _fontSize);
      await prefs.setString(_kBgModeKey, _bgMode.name);
    } catch (_) {}
  }

  Future<void> _saveTurnMode() async {
    await _saveReaderPrefs();
  }

  void _enterImmersive() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _exitImmersive() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _onScroll() {
    _updateCurrentChapterByScroll();
  }

  void _updateCurrentChapterByScroll() {
    if (_turnMode != _ReaderTurnMode.vertical) return;
    if (_chapters.isEmpty || !_scrollController.hasClients) return;
    final viewport = _scrollController.position.viewportDimension;
    int? found;
    double foundProgress = _chapterProgress;
    for (var i = 0; i < _chapters.length; i++) {
      final ctx = _chapterKeys[i]?.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= viewport * 0.35) {
        found = i;
        final height = box.size.height;
        final denom = (height - viewport * 0.6).clamp(1.0, double.infinity);
        foundProgress = ((-top) / denom).clamp(0.0, 1.0);
      }
    }
    if (found == null) return;
    // 恢复进行中：不允许滚动几何把章节切走（防止跳回章节0），
    // 但允许同章节内的进度跟踪，避免保存被卡死。
    if (!_initialProgressApplied &&
        _chapterProgress > 0.01 &&
        found != _currentIndex) {
      return;
    }
    final changed =
        found != _currentIndex ||
        (foundProgress - _chapterProgress).abs() > 0.01;
    if (!changed || !mounted) return;
    final chapterIndex = found;
    final safeProgress = (!_initialProgressApplied && _chapterProgress > 0.01)
        ? _chapterProgress // 恢复完成前保持目标进度，避免被滚动几何覆盖
        : ((_initialProgressApplied ||
                  foundProgress > 0.001 ||
                  _chapterProgress <= 0.01)
              ? foundProgress
              : _chapterProgress);
    setState(() {
      _currentIndex = chapterIndex;
      _chapterProgress = safeProgress;
    });
    _saveHistory(chapterIndex, progress: safeProgress);
    _ensureChapterLoaded(chapterIndex);
  }

  Future<void> _resolveNovelResume() async {
    final hasExplicitProgress = widget.initialProgress > 0;
    // 有明确进度就不覆盖；仅有章节号但没有章节内进度时，仍尝试补进度
    if (hasExplicitProgress) return;
    try {
      await legacy_user.UserStore().loadWatchHistory();
      // 精确匹配：有传入章节号时只采用该章节的记录；
      // 否则取该作品的第一条记录。
      legacy_user.WatchHistoryItem? local;
      for (final h in legacy_user.UserStore().watchHistory) {
        if (h.mid != AppConfig.novelMid ||
            h.videoId != widget.artId.toString()) {
          continue;
        }
        if (widget.initialIndex > 0) {
          if (h.episodeIndex == widget.initialIndex) {
            local = h;
            break;
          }
        } else if (local == null) {
          local = h;
        }
      }
      int idx;
      double progress;
      if (widget.initialIndex > 0) {
        idx = widget.initialIndex;
        progress = local != null
            ? (local.positionSeconds / 1000.0).clamp(0.0, 1.0)
            : 0.0;
      } else if (local != null) {
        idx = local.episodeIndex;
        progress = (local.positionSeconds / 1000.0).clamp(0.0, 1.0);
      } else {
        idx = _currentIndex;
        progress = 0.0;
      }
      // 服务端历史兜底（仅在没有本地记录/进度时）
      if (progress <= 0.01) {
        try {
          final server = await _api.fetchHistoryItem(
            vodId: widget.artId,
            mid: AppConfig.novelMid,
            episodeIndex: idx > 0 ? idx : null,
          );
          if (server != null &&
              ((idx > 0 && server.episodeIndex == idx) || idx <= 0) &&
              (server.progress > 0 || server.episodeIndex > 0)) {
            idx = server.episodeIndex;
            progress = (server.progress / 1000.0).clamp(0.0, 1.0);
          }
        } catch (_) {}
      }
      if (!mounted) return;
      if (idx != _currentIndex || (progress - _chapterProgress).abs() > 0.001) {
        setState(() {
          _currentIndex = idx;
          _chapterProgress = progress;
        });
      }
    } catch (_) {}
  }

  Future<void> _bootstrap() async {
    if (_sources.isNotEmpty) {
      setState(() => _loadingDetail = false);
      await _resolveNovelResume();
      await _ensureChapterLoaded(_currentIndex);
      _loadFavorite();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final hasProgress = widget.initialProgress > 0 || _chapterProgress > 0;
        if (hasProgress) {
          // 有恢复进度时直接恢复，避免先跳到章节顶部再跳进度位置
          _restoreInitialProgress();
        } else {
          _scrollToChapter(
            _currentIndex,
            jump: true,
            resetProgress: true,
          );
        }
      });
      return;
    }
    final generation = ++_detailGeneration;
    setState(() {
      _loadingDetail = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.fetchNovelDetail(widget.artId),
        _api.fetchNovelChapters(widget.artId),
      ]);
      if (!mounted || generation != _detailGeneration) return;
      final detail = results[0] as dynamic;
      final chaptersRaw = results[1] as dynamic;
      final sources = parseChapterSources(
        chaptersRaw,
        fallbackUnit: '章',
        baseUrl: _api.baseUrl,
      );
      final pic = asString(detail['art_pic'] ?? detail['pic'] ?? widget.pic);
      setState(() {
        _sources = sources;
        _detailPic = pic;
        _loadingDetail = false;
        if (_currentIndex >= _chapters.length) _currentIndex = 0;
        _markPaginationDirty();
      });
      await _resolveNovelResume();
      if (_currentIndex >= _chapters.length) _currentIndex = 0;
      await _ensureChapterLoaded(_currentIndex);
      _loadFavorite();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final hasProgress = widget.initialProgress > 0 || _chapterProgress > 0;
        if (hasProgress) {
          // 有恢复进度时直接恢复，避免先跳到章节顶部再跳进度位置
          _restoreInitialProgress();
        } else {
          _scrollToChapter(
            _currentIndex,
            jump: true,
            resetProgress: true,
          );
        }
      });
    } catch (e) {
      if (!mounted || generation != _detailGeneration) return;
      setState(() {
        _error = e.toString();
        _loadingDetail = false;
      });
    }
  }

  Future<void> _loadFavorite() async {
    try {
      final fav = await _api.isFavorite(widget.artId, mid: AppConfig.novelMid);
      if (mounted) setState(() => _favorite = fav);
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    if (!Session.instance.isLoggedIn) {
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoginPage()));
      return;
    }
    if (_favoriteBusy) return;
    setState(() => _favoriteBusy = true);
    final next = !_favorite;
    try {
      await _api.toggleFavorite(
        vodId: widget.artId,
        favorite: next,
        mid: AppConfig.novelMid,
      );
      if (mounted) setState(() => _favorite = next);
    } catch (e) {
      if (mounted) showGlassMessage(context, '操作失败：$e');
    } finally {
      if (mounted) setState(() => _favoriteBusy = false);
    }
  }

  Future<void> _downloadNovel() async {
    if (!Session.instance.isLoggedIn) {
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoginPage()));
      return;
    }
    if (_chapters.isEmpty) {
      showGlassMessage(context, '暂无可下载章节');
      return;
    }
    final chapters = List<ContentChapter>.from(_chapters);
    showGlassMessage(context, '正在准备下载 ${chapters.length} 章...');
    unawaited(() async {
      var added = 0;
      for (final chapter in chapters) {
        if (chapter.url.trim().isEmpty) continue;
        final chapterUrl = _api.resolveServerUrl(chapter.url);
        String rawText = '';
        try {
          // 小说章节通常是加密 token，需要先走解析接口拿正文；直接下载 URL 会失败/保存错误内容
          rawText = await _resolveNovelChapterRaw(chapter);
        } catch (_) {}
        DownloadManager().addAndStartTask(
          vodId: widget.artId.toString(),
          vodName: widget.title,
          vodPic: _detailPic,
          url: chapterUrl,
          referer: '',
          episode: chapter.name,
          forceFormat: 'txt',
          mid: 2,
          contentType: 'novel',
          rawText: rawText,
        );
        added++;
      }
      if (mounted) {
        showGlassMessage(context, added == 0 ? '暂无可下载章节' : '已添加 $added 章到下载');
      }
    }());
  }

  String? _decodePrefixedUrl(String raw) {
    final value = raw.trim();
    final match = RegExp(r'^([A-Za-z0-9]+)-([A-Za-z0-9+/_=-]+)$')
        .firstMatch(value);
    if (match == null) return null;
    final payload = match.group(2)!;
    String normalized = payload.replaceAll('-', '+').replaceAll('_', '/');
    final mod = normalized.length % 4;
    if (mod != 0)
      normalized = normalized.padRight(normalized.length + (4 - mod), '=');
    try {
      final decoded = utf8.decode(base64.decode(normalized));
      final uri = Uri.tryParse(decoded.trim());
      if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
        return decoded.trim();
      }
    } catch (_) {}
    return null;
  }

  Future<String> _resolveNovelChapterRaw(ContentChapter chapter) async {
    final source = _sources[_sourceIndex];
    final rawChapterUrl = chapter.url.trim();
    final decodedChapterUrl = _decodePrefixedUrl(rawChapterUrl);
    // 解析必须使用加密/原始章节链接（如 quanben-xxx token），不能解码后再解析。
    final parseTarget = rawChapterUrl;
    try {
      final resolved = await _api.resolvePlayDetailed(
        parseTarget,
        customParseUrl: source.parse.trim().isNotEmpty ? source.parse : null,
        // 小说章节优先走解析接口拿 content，前端直接展示 content。
        needsParse: true,
        from: source.from,
        module: 'novel',
        mid: AppConfig.novelMid,
      );
      // 只显示解析接口获取到的 content 内容。
      final content = resolved.content.trim();
      if (content.isNotEmpty) return content;
      // 兼容解析接口未返回 content 但返回了可拉取内容的 URL 的情况。
      final resolvedUrl = resolved.url.trim();
      if (resolvedUrl.isNotEmpty) return resolvedUrl;
      final sniffUrl = resolved.sniffUrl.trim();
      if (sniffUrl.isNotEmpty && !resolved.sniff) return sniffUrl;
    } catch (_) {
      // 解析失败时返回原始加密链接，后续仅尝试 JSON content 提取，不解码去解析目标站。
    }

    // 兜底保留原始链接；若是加密链接也不要替换成解码后的真实 URL。
    return decodedChapterUrl != null ? rawChapterUrl : rawChapterUrl;
  }

  Future<String> _fetchNovelText(
    String raw, {
    Set<String>? visited,
    int depth = 0,
  }) async {
    final v = raw.trim();
    if (v.isEmpty) return v;
    final seen = visited ?? <String>{};

    // 兼容后端/解析接口直接返回 JSON 字符串的情况：优先提取 content。
    if (v.startsWith('{') &&
        (v.contains('"content"') || v.contains('"data"'))) {
      try {
        final decoded = jsonDecode(v);
        if (decoded is Map) {
          final content =
              decoded['content'] ??
              (decoded['data'] is Map
                  ? (decoded['data'] as Map)['content']
                  : decoded['data']);
          if (content is String && content.trim().isNotEmpty) {
            return content.trim();
          }
        }
      } catch (_) {}
    }

    // 兜底：如果文本中夹带 JSON 片段，尝试提取 "content":"..."
    final m = RegExp(
      r'"content"\s*:\s*"((?:\\.|[^"\\])*)"',
      dotAll: true,
    ).firstMatch(v);
    if (m != null) {
      final rawContent = m.group(1);
      if (rawContent != null && rawContent.isNotEmpty) {
        try {
          final decoded = jsonDecode('"$rawContent"');
          if (decoded is String && decoded.trim().isNotEmpty) {
            return decoded.trim();
          }
        } catch (_) {
          final unescaped = rawContent
              .replaceAll(r'\n', '\n')
              .replaceAll(r'\r', '\r')
              .replaceAll(r'\t', '\t')
              .replaceAll(r'\"', '"')
              .replaceAll(r'\\', '\\');
          if (unescaped.trim().isNotEmpty) return unescaped.trim();
        }
      }
    }

    // 如果拿到的是 URL（解析未返回 content 时的兜底）：
    // 1) 优先尝试直接拉取（兼容返回 JSON content 的接口）
    // 2) 再尝试走后端 /v1/parse 解析该 URL
    // 仍不抓取/不展示章节 HTML 页面，避免把站点导航标题拼进正文。
    if (v.startsWith('http://') || v.startsWith('https://')) {
      // 解析/ sniff URL 也可能 A→B→A 环路或连续重定向；限制深度和已访问集合。
      if (!seen.add(v) || depth >= 8) return '';
      String? extractContentFromPayload(String payload) {
        final fetched = payload.trim();
        if (fetched.isEmpty) return null;
        if (fetched.startsWith('{') &&
            (fetched.contains('"content"') || fetched.contains('"data"'))) {
          try {
            final decoded = jsonDecode(fetched);
            if (decoded is Map) {
              final content =
                  decoded['content'] ??
                  (decoded['data'] is Map
                      ? (decoded['data'] as Map)['content']
                      : decoded['data']);
              if (content is String && content.trim().isNotEmpty) {
                return content.trim();
              }
            }
          } catch (_) {}
          final m2 = RegExp(
            r'"content"\s*:\s*"((?:\\.|[^"\\])*)"',
            dotAll: true,
          ).firstMatch(fetched);
          if (m2 != null) {
            final rawContent = m2.group(1);
            if (rawContent != null && rawContent.isNotEmpty) {
              try {
                final decoded = jsonDecode('"$rawContent"');
                if (decoded is String && decoded.trim().isNotEmpty) {
                  return decoded.trim();
                }
              } catch (_) {}
            }
          }
        }
        return null;
      }

      try {
        final fetched = await _api.fetchText(v);
        final content = extractContentFromPayload(fetched);
        if (content != null) return content;
      } catch (_) {}

      // 有些章节 URL 需要再次通过解析接口拿到 content（而不是直接 GET 内容）。
      try {
        final resolved = await _api.resolvePlayDetailed(
          v,
          needsParse: true,
          module: 'novel',
          mid: AppConfig.novelMid,
        );
        final content = resolved.content.trim();
        if (content.isNotEmpty) return content;
        final nextUrl = resolved.url.trim();
        if (nextUrl.isNotEmpty && nextUrl != v) {
          final next = await _fetchNovelText(
            nextUrl,
            visited: seen,
            depth: depth + 1,
          );
          if (next.trim().isNotEmpty) return next;
        }
        // 兼容解析接口返回 sniffUrl 且该 URL 可直接返回 JSON content 的情况
        final sniffUrl = resolved.sniffUrl.trim();
        if (sniffUrl.isNotEmpty && sniffUrl != v && sniffUrl != nextUrl) {
          final next = await _fetchNovelText(
            sniffUrl,
            visited: seen,
            depth: depth + 1,
          );
          if (next.trim().isNotEmpty) return next;
        }
      } catch (_) {}

      // URL 不是可用的 content JSON，返回空，避免把网页/链接显示为正文
      return '';
    }

    // 已经是解析得到的正文内容（非 URL/非 JSON 包装）时直接显示。
    return v;
  }

  void _markPaginationDirty() {
    _paginationVersion++;
  }

  Future<void> _ensureChapterLoaded(int index) async {
    if (index < 0 || index >= _chapters.length) return;
    if (_contentCache.containsKey(index) || _loadingChapters.contains(index)) {
      return;
    }
    _loadingChapters.add(index);
    final chapter = _chapters[index];
    try {
      final raw = await _resolveNovelChapterRaw(chapter);
      final text = await _fetchNovelText(raw);
      final cleaned = _cleanChapterContent(
        text,
        chapter.name,
        widget.title,
      ).trim();
      _contentCache[index] = cleaned.isEmpty ? _kLoadError : cleaned;
      _markPaginationDirty();
    } catch (_) {
      _contentCache[index] = _kLoadError;
      _markPaginationDirty();
    } finally {
      _loadingChapters.remove(index);
      if (mounted) setState(() {});
      // 章节内容加载后重试恢复进度（翻页模式需要分页完成）
      if (mounted &&
          index == _currentIndex &&
          !_initialProgressApplied &&
          (_chapterProgress > 0.01 || widget.initialProgress > 0)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_initialProgressApplied) _restoreInitialProgress();
        });
      }
    }
  }

  void _trimChapterCache(int currentIndex) {
    final keep = <int>{currentIndex, currentIndex + 1, currentIndex + 2};
    final removeKeys = _contentCache.keys
        .where((k) => !keep.contains(k))
        .toList();
    for (final k in removeKeys) {
      _contentCache.remove(k);
    }
    if (removeKeys.isNotEmpty) {
      _markPaginationDirty();
    }
  }

  void _saveHistory(int index, {double? progress}) {
    if (widget.artId <= 0 || _sources.isEmpty) return;
    final p = (progress ?? _chapterProgress).clamp(0.0, 1.0);
    // 恢复完成前不要把 0 进度覆盖已有阅读记录
    if (!_initialProgressApplied &&
        p <= 0.01 &&
        (widget.initialProgress > 0 || _chapterProgress > 0.01)) {
      return;
    }
    // 不允许用 0 进度覆盖已有阅读记录（否则 resume 会从头开始）。
    // 非 0 回退由后端按需处理，这里不拦截正常阅读产生的进度上报。
    final nowSeconds = (p * 1000).round();
    for (final h in legacy_user.UserStore().watchHistory) {
      if (h.mid == AppConfig.novelMid &&
          h.videoId == widget.artId.toString() &&
          h.episodeIndex == index) {
        if (h.positionSeconds > 0 && nowSeconds <= 0) return;
        break;
      }
    }
    unawaited(
      legacy_user.UserStore().addWatchHistory(
        legacy_user.WatchHistoryItem(
          mid: AppConfig.novelMid,
          videoId: widget.artId.toString(),
          episodeIndex: index,
          positionSeconds: (p * 1000).round(),
          playFrom: _sources[_sourceIndex].from,
          timestamp: DateTime.now(),
          videoTitle: widget.title,
          videoCover: _detailPic,
        ),
      ),
    );
  }

  static String _cleanChapterContent(
    String text,
    String chapterName,
    String novelName,
  ) {
    // 前端不做内容过滤（不删正文内容），仅做排版归一化：
    // 统一换行、剥离 HTML 标签/实体、压缩空行，避免段间距过大和底部空白。
    var t = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (t.contains(r'\n') || t.contains(r'\r') || t.contains(r'\t')) {
      t = t
          .replaceAll(r'\r\n', '\n')
          .replaceAll(r'\n', '\n')
          .replaceAll(r'\r', '\n')
          .replaceAll(r'\t', '    ');
    }

    // 兼容 HTML/富文本片段
    t = t
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</div\s*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</li\s*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<p[^>]*>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<div[^>]*>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&ensp;', ' ')
        .replaceAll('&emsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");

    // 按段落拆分：即使已有换行，也可能存在“首段与次段被合并在同一行”的情况。
    // 1) 句末标点 + 下一段缩进（全角空格/4空格） => 换行
    t = t.replaceAllMapped(
      RegExp(
        r'([。！？!?”"」』…）\)\]」】])\s*[\u3000]{2,}|([。！？!?”"」』…）\)\]」】])\s{4,}',
      ),
      (m) => '${m.group(1) ?? m.group(2)}\n',
    );
    // 2) 兜底：行内出现“非空白字符 + 全角空格缩进”视为新段落（修复首段未分段）
    t = t.replaceAllMapped(
      RegExp(r'([^\n\s])([\u3000]{2,})'),
      (m) => '${m.group(1)}\n',
    );

    final lines = t
        .split('\n')
        .map((e) => e.replaceAll(RegExp(r'\s+$'), ''))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (lines.isEmpty) return '';
    return lines.join('\n');
  }

  String _chapterTitle(int index) {
    final no = index + 1;
    final name = (index >= 0 && index < _chapters.length)
        ? _chapters[index].name.trim()
        : '';
    if (name.isEmpty) return '第$no章';
    final normalized = name.replaceAll(RegExp(r'\s+'), '');
    if (RegExp(r'^第[0-9零〇一二三四五六七八九十百千万两]+[章节回卷集部篇]').hasMatch(normalized)) {
      return name;
    }
    return '第$no章 $name';
  }

  static String _applyFirstLineIndent(String text, {String? chapterTitle}) {
    if (text.isEmpty) return text;
    var normalized = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</div\s*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&ensp;', ' ')
        .replaceAll('&emsp;', '\u3000')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");

    // 若正文开头粘了章节标题（同一行），先拆掉标题
    if (chapterTitle != null && chapterTitle.trim().isNotEmpty) {
      final t = chapterTitle.trim();
      final escaped = RegExp.escape(t);
      normalized = normalized.replaceFirst(
        RegExp(r'^\s*' + escaped + r'\s*'),
        '',
      );
    }

    // 先处理“句末标点 + 下一段缩进”被挤在同一行的情况
    normalized = normalized.replaceAllMapped(
      RegExp(r'([。！？!?”"」』…）\)\]」】])\s*(?:\u3000{2,}| {4,})(?=\S)'),
      (m) => '${m.group(1)}\n',
    );

    final rawLines = normalized.split(RegExp(r'\n+'));
    final out = <String>[];
    final adPatterns = <RegExp>[
      RegExp(r'一秒记住.*免费阅读'),
      RegExp(r'精彩网络小说免费阅读'),
      RegExp(r'最新章节.*请记住'),
      RegExp(r'最新网址[:：]'),
    ];

    for (final rawLine in rawLines) {
      if (rawLine.trim().isEmpty) continue;
      // 有些源把段落缩进写在同一行里（如“...。　　下一段...”），这里补充分段。
      final parts = rawLine.split(
        RegExp(r'(?<=[^\s])(?:\u3000{2,}| {2,})(?=\S)'),
      );
      for (final part in parts) {
        final stripped = part.replaceAll(
          RegExp(r'^[\s\u3000]+|[\s\u3000]+$'),
          '',
        );
        if (stripped.isEmpty) continue;
        // 去重：正文首行若就是章节标题，不当正文输出
        if (chapterTitle != null && stripped.trim() == chapterTitle.trim())
          continue;
        if (adPatterns.any((p) => p.hasMatch(stripped))) continue;
        out.add('\u3000\u3000$stripped');
      }
    }
    // 不要 trim()：会把第一段刚加上的 \u3000\u3000 首行缩进删掉
    // 用空行分隔段落，保证单 Text 渲染时段间距明显（分页/翻页模式也生效）
    return out.join('\n\n').replaceAll(RegExp(r'\n+$'), '');
  }

  static String _stripHtml(String html) {
    var text = html
        .replaceAll(
          RegExp(r'<script[\s\S]*?</script>', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(p|div|h[1-6]|li)>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '');
    text = text
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
    return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  Color _bgColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (_bgMode) {
      case _ReaderBgMode.day:
        return isDark ? const Color(0xFF1A1A1A) : const Color(0xFFF7F4EC);
      case _ReaderBgMode.night:
        return const Color(0xFF111318);
      case _ReaderBgMode.custom:
        return _customBg;
    }
  }

  Color _fgColor(BuildContext context) {
    final bg = _bgColor(context);
    return bg.computeLuminance() > 0.5
        ? const Color(0xFF1E2430)
        : const Color(0xFFE9EEF8);
  }

  void _toggleOverlay() {
    setState(() => _overlayVisible = !_overlayVisible);
    _syncNativeVolumeKeyPaging();
    if (_overlayVisible) {
      _exitImmersive();
      // 菜单显示时恢复系统音量控制（不再拦截音量键翻页）
      unawaited(_restoreSystemVolume());
    } else {
      _enterImmersive();
      // 回到全屏阅读时刷新基准音量，避免误触发翻页
      unawaited(_captureSystemVolume());
    }
  }

  void _handleReaderTap(TapUpDetails d) {
    if (_turnMode == _ReaderTurnMode.vertical) {
      _toggleOverlay();
      return;
    }
    final w = MediaQuery.of(context).size.width;
    final x = d.globalPosition.dx;
    if (x < w * 0.28) {
      if (_flatPageIndex > 0) {
        _goToFlatPage(_flatPageIndex - 1, animate: true);
      } else {
        _toggleOverlay();
      }
    } else if (x > w * 0.72) {
      if (_flatPageIndex < _flatPages.length - 1) {
        _goToFlatPage(_flatPageIndex + 1, animate: true);
      } else {
        _toggleOverlay();
      }
    } else {
      _toggleOverlay();
    }
  }

  void _goToFlatPage(int target, {required bool animate}) {
    final t = target.clamp(0, (_flatPages.length - 1).clamp(0, 999999));
    if (_turnMode == _ReaderTurnMode.simulation) {
      if (!_turnableController.hasClients) return;
      if (!animate) {
        _turnableController.jumpToPage(t);
        return;
      }
      final current = _turnableController.currentPageIndex;
      final delta = t - current;
      if (delta == 1 || t == _flatPageIndex + 1) {
        _turnableController.nextPage();
      } else if (delta == -1 || t == _flatPageIndex - 1) {
        _turnableController.previousPage();
      } else {
        _turnableController.animateToPage(t);
      }
      return;
    }
    final pc = _pageController;
    if (pc == null || !pc.hasClients) return;
    if (animate) {
      pc.animateToPage(
        t,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubic,
      );
    } else {
      pc.jumpToPage(t);
    }
  }

  void _scrollToChapter(
    int index, {
    bool jump = false,
    bool resetProgress = true,
  }) {
    if (index < 0 || index >= _chapters.length) return;
    _ensureChapterLoaded(index);
    if (index + 1 < _chapters.length) _ensureChapterLoaded(index + 1);
    if (resetProgress) {
      _chapterProgress = 0.0;
      _dragChapterProgress = null;
    }
    if (_turnMode != _ReaderTurnMode.vertical) {
      setState(() => _currentIndex = index);
      final target = _flatPages.indexWhere((p) => p['chapter'] == index);
      final dest = target >= 0 ? target : 0;
      if (_turnMode == _ReaderTurnMode.simulation) {
        if (_turnableController.hasClients) {
          if (jump) {
            _turnableController.jumpToPage(dest);
          } else {
            final current = _turnableController.currentPageIndex;
            final delta = dest - current;
            if (delta == 1 || dest == _flatPageIndex + 1) {
              _turnableController.nextPage();
            } else if (delta == -1 || dest == _flatPageIndex - 1) {
              _turnableController.previousPage();
            } else {
              _turnableController.animateToPage(dest);
            }
          }
        } else {
          _flatPageIndex = dest;
        }
      } else {
        if (target >= 0 &&
            _pageController != null &&
            _pageController!.hasClients) {
          if (jump) {
            _pageController!.jumpToPage(target);
          } else {
            _pageController!.animateToPage(
              target,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          }
        } else {
          _pageController?.dispose();
          _pageController = null;
          _flatPageIndex = dest;
        }
      }
      if (!resetProgress) {
        _saveHistory(index);
      }
      return;
    }
    final ctx = _chapterKeys[index]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: jump ? Duration.zero : const Duration(milliseconds: 250),
        alignment: 0.0,
      );
      setState(() => _currentIndex = index);
      if (!resetProgress) {
        _saveHistory(index);
      }
      return;
    }
    if (_scrollController.hasClients) {
      final target =
          (_scrollController.position.maxScrollExtent *
                  (index / (_chapters.length.clamp(1, 999999))))
              .clamp(0.0, _scrollController.position.maxScrollExtent);
      if (jump) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    }
    setState(() => _currentIndex = index);
    if (!resetProgress) {
      _saveHistory(index);
    }
  }

  void _goChapter(int delta) {
    final prev = _currentIndex;
    final next = (_currentIndex + delta).clamp(0, _chapters.length - 1);
    _scrollToChapter(next);
    if (delta > 0 && next > prev) {
      _adScheduler.onChapterCompleted(chapterIndex: prev);
      unawaited(_adScheduler.tryShowAtPausePoint(reason: 'novel_next_chapter'));
    }
  }

  void _restoreInitialProgress() {
    if (_initialProgressApplied) return;
    final target = widget.initialProgress > 0
        ? widget.initialProgress.clamp(0.0, 1.0)
        : _chapterProgress.clamp(0.0, 1.0);
    if (target <= 0) {
      _initialProgressApplied = true;
      return;
    }
    void attempt(int triesLeft) {
      if (!mounted || _initialProgressApplied) return;

      // 翻页模式（仿真/横向）：按章节内页码比例恢复
      if (_turnMode != _ReaderTurnMode.vertical) {
        final chapterPages = <int>[];
        for (var i = 0; i < _flatPages.length; i++) {
          final p = _flatPages[i];
          if (p['chapter'] == _currentIndex && p['text'] != null)
            chapterPages.add(i);
        }
        if (chapterPages.isEmpty) {
          if (triesLeft > 0) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => attempt(triesLeft - 1),
            );
          } else {
            // 章内容完全未就绪时放弃，不要在此虚设已恢复，
            // 否则后续流程会认为恢复完成而停在章节开头。
          }
          return;
        }
        final localIdx = ((chapterPages.length - 1) * target).round().clamp(
          0,
          chapterPages.length - 1,
        );
        final dest = chapterPages[localIdx];
        if (_turnMode == _ReaderTurnMode.simulation) {
          if (_turnableController.hasClients) {
            _turnableController.jumpToPage(dest);
            _flatPageIndex = dest;
            _currentPageInChapter =
                (_flatPages[dest]['pageInChapter'] as int?) ?? localIdx;
            _initialProgressApplied = true;
            _chapterProgress = target;
            _saveHistory(_currentIndex, progress: target);
            if (mounted) setState(() {});
            return;
          }
          // 控制器尚未 attach：记录目标页并重试，避免标记已恢复后停在第0页
          _flatPageIndex = dest;
          _currentPageInChapter =
              (_flatPages[dest]['pageInChapter'] as int?) ?? localIdx;
          if (triesLeft > 0) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => attempt(triesLeft - 1),
            );
          }
          return;
        } else {
          final pc = _pageController;
          if (pc != null && pc.hasClients) {
            pc.jumpToPage(dest);
            _flatPageIndex = dest;
            _currentPageInChapter =
                (_flatPages[dest]['pageInChapter'] as int?) ?? localIdx;
            _initialProgressApplied = true;
            _chapterProgress = target;
            _saveHistory(_currentIndex, progress: target);
            if (mounted) setState(() {});
            return;
          }
          if (pc == null) {
            // 首次创建 PageController 时会使用 initialPage=_flatPageIndex
            _flatPageIndex = dest;
            _currentPageInChapter =
                (_flatPages[dest]['pageInChapter'] as int?) ?? localIdx;
            _initialProgressApplied = true;
            _chapterProgress = target;
            _saveHistory(_currentIndex, progress: target);
            if (mounted) setState(() {});
            return;
          }
          // controller 存在但未 attach，重试
          _flatPageIndex = dest;
          _currentPageInChapter =
              (_flatPages[dest]['pageInChapter'] as int?) ?? localIdx;
          if (triesLeft > 0) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => attempt(triesLeft - 1),
            );
          }
          return;
        }
      }

      // 只有真实正文加载完成后才能按比例恢复；否则 loading 占位高度很小，
      // 会把进度错误地恢复到章节开头并提前标记完成。
      final contentReady =
          _contentCache[_currentIndex] != null &&
          _contentCache[_currentIndex] != _kLoadError;
      final ctx = _chapterKeys[_currentIndex]?.currentContext;
      final box = ctx?.findRenderObject() as RenderBox?;
      if (!contentReady ||
          ctx == null ||
          box == null ||
          !box.hasSize ||
          !_scrollController.hasClients) {
        if (triesLeft > 0) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => attempt(triesLeft - 1),
          );
        } else {
          // 章内容完全未就绪时放弃，不要在此虚设已恢复，
          // 否则后续流程会认为恢复完成而停在章节开头。
        }
        return;
      }
      final viewport = _scrollController.position.viewportDimension;
      final top = box.localToGlobal(Offset.zero).dy;
      final chapterTopInScroll = _scrollController.offset + top;
      final denom = (box.size.height - viewport * 0.6).clamp(
        1.0,
        double.infinity,
      );
      final dest = (chapterTopInScroll + target * denom).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.jumpTo(dest);
      _initialProgressApplied = true;
      _restoreTargetComputed = false;
      _chapterProgress = target;
      _saveHistory(_currentIndex, progress: target);
      if (mounted) setState(() {});
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => attempt(600));
  }

  void _seekChapterProgress(double progress) {
    final p = progress.clamp(0.0, 1.0);
    if (_chapters.isEmpty) return;

    // 翻页模式（仿真/横向）：按本章页码比例跳转
    if (_turnMode != _ReaderTurnMode.vertical) {
      final chapterPages = <int>[];
      for (var i = 0; i < _flatPages.length; i++) {
        final page = _flatPages[i];
        if (page['chapter'] == _currentIndex && page['text'] != null)
          chapterPages.add(i);
      }
      if (chapterPages.isEmpty) {
        // 内容未分页完成时仅记录进度，待加载后可恢复
        setState(() => _chapterProgress = p);
        _saveHistory(_currentIndex, progress: p);
        return;
      }
      final localIdx = ((chapterPages.length - 1) * p).round().clamp(
        0,
        chapterPages.length - 1,
      );
      final dest = chapterPages[localIdx];
      if (_turnMode == _ReaderTurnMode.simulation) {
        if (_turnableController.hasClients) {
          _turnableController.jumpToPage(dest);
        } else {
          _flatPageIndex = dest;
        }
      } else {
        final pc = _pageController;
        if (pc != null && pc.hasClients) {
          pc.jumpToPage(dest);
        } else {
          _flatPageIndex = dest;
        }
      }
      _initialProgressApplied = true;
      setState(() => _chapterProgress = p);
      _saveHistory(_currentIndex, progress: p);
      return;
    }

    if (!_scrollController.hasClients) return;
    final ctx = _chapterKeys[_currentIndex]?.currentContext;
    final box = ctx?.findRenderObject() as RenderBox?;
    if (ctx == null || box == null || !box.hasSize) return;
    final viewport = _scrollController.position.viewportDimension;
    final top = box.localToGlobal(Offset.zero).dy;
    final chapterTopInScroll = _scrollController.offset + top;
    final denom = (box.size.height - viewport * 0.6).clamp(
      1.0,
      double.infinity,
    );
    final dest = (chapterTopInScroll + p * denom).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.jumpTo(dest);
    _initialProgressApplied = true;
    setState(() => _chapterProgress = p);
    _saveHistory(_currentIndex, progress: p);
  }

  Future<void> _switchSource() async {
    if (_sourceSwitching) return;
    _sourceSwitching = true;
    try {
      Future<void> reloadSources() async {
        try {
          final chaptersRaw = await _api.fetchNovelChapters(widget.artId);
          final sources = parseChapterSources(
            chaptersRaw,
            fallbackUnit: '章',
            baseUrl: _api.baseUrl,
          );
          if (mounted && sources.isNotEmpty) {
            final currentFrom = _sources.isNotEmpty
                ? _sources[_sourceIndex.clamp(0, _sources.length - 1)].from
                : '';
            final currentLabel = _sources.isNotEmpty
                ? _sources[_sourceIndex.clamp(0, _sources.length - 1)].label
                : '';
            var nextIndex = _sourceIndex;
            if (currentFrom.isNotEmpty) {
              final idx = sources.indexWhere((e) => e.from == currentFrom);
              if (idx >= 0) nextIndex = idx;
            } else if (currentLabel.isNotEmpty) {
              final idx = sources.indexWhere((e) => e.label == currentLabel);
              if (idx >= 0) nextIndex = idx;
            }
            nextIndex = nextIndex.clamp(0, sources.length - 1);
            setState(() {
              _sources = sources;
              _sourceIndex = nextIndex;
            });
          }
        } catch (_) {}
      }

      await reloadSources();
      if (_sources.length <= 1) {
        // 再尝试刷新一次，避免首次解析/缓存导致误判
        await reloadSources();
      }
      if (!mounted) return;
      if (_sources.isEmpty) {
        showGlassMessage(context, '暂无可用来源');
        return;
      }

      final isDark = Theme.of(context).brightness == Brightness.dark;
      final sheetText = isDark ? Colors.white : GlassPalette.ink;
      final sheetSub = isDark ? Colors.white70 : GlassPalette.inkSoft;

      final selected = await showGlassSheet<int>(
        context,
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                '切换来源（${_sources.length}）',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: sheetText,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.55,
              ),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _sources.length,
                itemBuilder: (context, i) {
                  final source = _sources[i];
                  final selected = i == _sourceIndex;
                  final label = source.label.isNotEmpty
                      ? source.label
                      : '来源${i + 1}';
                  final count = source.chapters.length;
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    title: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: selected ? GlassPalette.accent : sheetText,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      count > 0 ? '$count章' : '章节未知',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: sheetSub, fontSize: 12),
                    ),
                      onTap: () => Navigator.of(ctx).pop(i),
                  );
                },
              ),
            ),
          ],
        ),
      );
      if (selected == null || selected == _sourceIndex || !mounted) return;
      final newIndex = _currentIndex.clamp(
        0,
        (_sources[selected].chapters.length - 1).clamp(0, 999999),
      );
      setState(() {
        _sourceIndex = selected;
        _currentIndex = newIndex;
        _chapterProgress = 0.0;
        _dragChapterProgress = null;
        _contentCache.clear();
        _loadingChapters.clear();
        _chapterKeys.clear();
        _markPaginationDirty();
        _clearPageWidgetCache();
        _flatPages = const [];
        _lastPaginationVersion = -1;
      });
      if (_turnMode != _ReaderTurnMode.vertical) {
        _pageController?.dispose();
        _pageController = null;
        _flatPageIndex = 0;
      }
      await _ensureChapterLoaded(newIndex);
      if (newIndex + 1 < _sources[selected].chapters.length)
        await _ensureChapterLoaded(newIndex + 1);
      if (mounted) setState(() {});
    } finally {
      _sourceSwitching = false;
    }
  }

  Future<void> _openCatalog() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetText = isDark ? Colors.white : GlassPalette.ink;
    final sheetSub = isDark ? Colors.white70 : GlassPalette.inkSoft;
    final selected = await showGlassSheet<int>(
      context,
      builder: (context) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.68,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '目录 · ${_chapters.length} 章',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: sheetText,
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                itemCount: _chapters.length,
                itemBuilder: (context, i) => ListTile(
                  dense: true,
                  title: Text(
                    _chapters[i].name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: i == _currentIndex
                          ? GlassPalette.accent
                          : sheetSub,
                      fontWeight: i == _currentIndex
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                  onTap: () => Navigator.of(context).pop(i),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (selected != null) _scrollToChapter(selected, jump: true);
  }

  Future<void> _openSettings() async {
    await showGlassSheet<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          Widget colorDot(
            Color color, {
            bool selected = false,
            VoidCallback? onTap,
          }) {
            return GestureDetector(
              onTap: onTap,
              child: Container(
                width: 34,
                height: 34,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? GlassPalette.accent
                        : Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.2),
                    width: selected ? 2 : 1,
                  ),
                ),
              ),
            );
          }

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '阅读设置',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '字号 ${_fontSize.round()}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    GestureDetector(
                      onTap: _fontSize <= 14
                          ? null
                          : () {
                              final v = (_fontSize - 1).clamp(14.0, 30.0);
                              setSheetState(() => _fontSize = v);
                              setState(() {});
                              _saveReaderPrefs();
                            },
                      child: SizedBox(
                        width: 40,
                        child: Text(
                          'A-',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _fontSize <= 14
                                ? Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.3)
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        value: _fontSize.clamp(14.0, 30.0),
                        min: 14,
                        max: 30,
                        divisions: 16,
                        label: _fontSize.round().toString(),
                        onChanged: (v) {
                          setSheetState(() => _fontSize = v);
                          setState(() {});
                        },
                        onChangeEnd: (_) => _saveReaderPrefs(),
                      ),
                    ),
                    GestureDetector(
                      onTap: _fontSize >= 30
                          ? null
                          : () {
                              final v = (_fontSize + 1).clamp(14.0, 30.0);
                              setSheetState(() => _fontSize = v);
                              setState(() {});
                              _saveReaderPrefs();
                            },
                      child: SizedBox(
                        width: 40,
                        child: Text(
                          'A+',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: _fontSize >= 30
                                ? Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.3)
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '背景颜色',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    colorDot(
                      const Color(0xFFF7F4EC),
                      selected: _bgMode == _ReaderBgMode.day,
                      onTap: () {
                        setSheetState(() => _bgMode = _ReaderBgMode.day);
                        setState(() {});
                        _saveReaderPrefs();
                      },
                    ),
                    colorDot(
                      const Color(0xFF111318),
                      selected: _bgMode == _ReaderBgMode.night,
                      onTap: () {
                        setSheetState(() => _bgMode = _ReaderBgMode.night);
                        setState(() {});
                        _saveReaderPrefs();
                      },
                    ),
                    colorDot(
                      const Color(0xFFE9DCC3),
                      selected:
                          _bgMode == _ReaderBgMode.custom &&
                          _customBg == const Color(0xFFE9DCC3),
                      onTap: () {
                        setSheetState(() {
                          _bgMode = _ReaderBgMode.custom;
                          _customBg = const Color(0xFFE9DCC3);
                        });
                        setState(() {});
                        _saveReaderPrefs();
                      },
                    ),
                    colorDot(
                      const Color(0xFFDCE8D2),
                      selected:
                          _bgMode == _ReaderBgMode.custom &&
                          _customBg == const Color(0xFFDCE8D2),
                      onTap: () {
                        setSheetState(() {
                          _bgMode = _ReaderBgMode.custom;
                          _customBg = const Color(0xFFDCE8D2);
                        });
                        setState(() {});
                        _saveReaderPrefs();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '屏幕常亮',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.86),
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    '阅读时保持屏幕不息屏',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.55),
                      fontSize: 12,
                    ),
                  ),
                  value: _keepScreenOn,
                  onChanged: (v) {
                    setSheetState(() => _keepScreenOn = v);
                    setState(() => _keepScreenOn = v);
                    _applyKeepScreenOn();
                    _saveReaderPrefs();
                  },
                ),
                const SizedBox(height: 4),
                Text(
                  '翻页',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in const [
                      (_ReaderTurnMode.simulation, '仿真'),
                      (_ReaderTurnMode.cover, '覆盖'),
                      (_ReaderTurnMode.slide, '平移'),
                      (_ReaderTurnMode.vertical, '上下'),
                    ])
                      ChoiceChip(
                        label: Text(e.$2),
                        selected: _turnMode == e.$1,
                        onSelected: (_) {
                          final prev = _turnMode;
                          final next = e.$1;
                          if (prev == next) return;
                          setSheetState(() => _turnMode = next);
                          // Keep reading progress consistent across modes.
                          if (prev == _ReaderTurnMode.vertical) {
                            // vertical updates _chapterProgress; recompute pageInChapter for paged modes.
                            _initialProgressApplied = false;
                          } else {
                            // paged updates _currentPageInChapter/_chapterProgress.
                            _initialProgressApplied = true;
                          }
                          _pageController?.dispose();
                          _pageController = null;
                          // keep _flatPageIndex/_currentPageInChapter/_chapterProgress/_currentIndex
                          _markPaginationDirty();
                          setState(() => _turnMode = next);
                          _saveTurnMode();
                          if (next == _ReaderTurnMode.vertical) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (!mounted) return;
                              _scrollToChapter(
                                _currentIndex,
                                jump: true,
                                resetProgress: false,
                              );
                            });
                          }
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    '音量键翻页',
                    style: TextStyle(color: GlassPalette.inkSoft, fontSize: 14),
                  ),
                  subtitle: const Text(
                    '音量上键上一页，音量下键下一页',
                    style: TextStyle(
                      color: GlassPalette.inkFaint,
                      fontSize: 11,
                    ),
                  ),
                  value: _volumeKeyPaging,
                  onChanged: (v) {
                    setSheetState(() => _volumeKeyPaging = v);
                    setState(() => _volumeKeyPaging = v);
                    _syncNativeVolumeKeyPaging();
                    _saveTurnMode();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = _bgColor(context);
    final fg = _fgColor(context);
    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapUp: (d) => _handleReaderTap(d),
            child: RepaintBoundary(
              child: _loadingDetail
                  ? Center(child: CircularProgressIndicator(color: fg))
                  : _error != null
                  ? GlassErrorView(message: _error!, onRetry: _bootstrap)
                  : _buildReaderBody(fg),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              offset: _overlayVisible ? Offset.zero : const Offset(0, -1),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: _overlayVisible ? 1 : 0,
                child: IgnorePointer(
                  ignoring: !_overlayVisible,
                  child: _topOverlay(fg, bg),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              offset: _overlayVisible ? Offset.zero : const Offset(0, 1),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: _overlayVisible ? 1 : 0,
                child: IgnorePointer(
                  ignoring: !_overlayVisible,
                  child: _bottomOverlay(fg, bg),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReaderBody(Color fg) {
    if (_turnMode == _ReaderTurnMode.vertical)
      return _buildContinuousReader(fg);
    return _buildPagedReader(fg);
  }

  void _clearPageWidgetCache() => _pageWidgetCache.clear();

  List<Map<String, dynamic>> _buildFlatPages(Size area, TextScaler textScaler) {
    final pages = <Map<String, dynamic>>[];
    if (_chapters.isEmpty) return pages;
    final style = TextStyle(
      fontSize: _fontSize,
      height: 1.8,
      color: const Color(0xFF1E2430),
    );
    final titleStyle = TextStyle(
      fontSize: _fontSize + 2,
      fontWeight: FontWeight.w700,
      height: 1.35,
      color: const Color(0xFF1E2430),
    );
    final contentWidth = area.width.clamp(100.0, 2000.0);
    final contentHeight = area.height.clamp(100.0, 5000.0);
    for (var ci = 0; ci < _chapters.length; ci++) {
      final content = _contentCache[ci];
      final chapterTitle = _chapterTitle(ci);
      if (content == null || content == _kLoadError) {
        pages.add({
          'chapter': ci,
          'text': null,
          'title': chapterTitle,
          'showTitle': true,
          'pageInChapter': 0,
          'totalInChapter': 1,
          'error': content == _kLoadError,
        });
        continue;
      }
      // 只显示解析接口获取到的 content 内容。
      final rawText = content.isEmpty ? '(本章暂无内容)' : content;
      final text = _applyFirstLineIndent(rawText, chapterTitle: chapterTitle);

      final titlePainter = TextPainter(
        text: TextSpan(text: chapterTitle, style: titleStyle),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: contentWidth);
      // 仅章节开头（第一页）显示“第x章 章节名”
      // 与渲染一致：标题文字高度 + 底部间距(10)；留 2px 安全边距避免 TextPainter 舍入导致溢出
      final titleBlockHeight = titlePainter.height + 10;
      final firstBodyHeight = (contentHeight - titleBlockHeight - 2).clamp(
        80.0,
        contentHeight,
      );
      final nextBodyHeight = (contentHeight - 2).clamp(80.0, contentHeight);

      final pageTexts = <String>[];
      var offset = 0;
      while (offset < text.length) {
        final h = pageTexts.isEmpty ? firstBodyHeight : nextBodyHeight;
        int lo = 1, hi = text.length - offset, fit = 1;
        while (lo <= hi) {
          final mid = (lo + hi) >> 1;
          final sub = text.substring(offset, offset + mid);
          final p2 = TextPainter(
            text: TextSpan(text: sub, style: style),
            textDirection: TextDirection.ltr,
            textScaler: textScaler,
            maxLines: null,
          );
          p2.layout(maxWidth: contentWidth);
          if (p2.height <= h) {
            fit = mid;
            lo = mid + 1;
          } else {
            hi = mid - 1;
          }
        }
        // 尽量在换行处断页；空格仅在接近页尾时使用，避免过早断页造成底部空白
        var end = offset + fit;
        if (end < text.length) {
          final minBreak = offset + (fit * 0.92).floor();
          final nl = text.lastIndexOf('\n', end);
          if (nl >= minBreak) {
            end = nl + 1;
          } else {
            final sp = text.lastIndexOf(' ', end);
            if (sp >= minBreak && (fit - (sp - offset)) <= 8) end = sp + 1;
          }
        }
        if (end <= offset) end = offset + fit;
        // 避免把一个“半行/半字符边界”之后的空白字符留到下一页顶部
        while (end < text.length) {
          final c = text[end];
          if (c == ' ' || c == '\t' || c == '\r') {
            end++;
            continue;
          }
          break;
        }
        pageTexts.add(text.substring(offset, end).trimRight());
        offset = end;
        while (offset < text.length &&
            (text[offset] == '\n' ||
                text[offset] == ' ' ||
                text[offset] == '\t' ||
                text[offset] == '\r')) {
          offset++;
        }
      }
      if (pageTexts.isEmpty) pageTexts.add(text.trim());
      for (var pi = 0; pi < pageTexts.length; pi++) {
        pages.add({
          'chapter': ci,
          'text': pageTexts[pi],
          'title': chapterTitle,
          'showTitle': pi == 0,
          'pageInChapter': pi,
          'totalInChapter': pageTexts.length,
        });
      }
    }
    return pages;
  }

  Widget _buildPagedReader(Color fg) {
    if (_chapters.isEmpty)
      return Center(
        child: Text('暂无章节', style: TextStyle(color: fg)),
      );
    return LayoutBuilder(
      builder: (context, constraints) {
        // 给仿真翻页/阅读留出安全边距：右侧更大，避免卷边遮挡正文；分页宽度同步扣除。
        final safeTop = MediaQuery.viewPaddingOf(context).top;
        final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
        final pagePadding = EdgeInsets.fromLTRB(
          24,
          20 + safeTop,
          34,
          28 + safeBottom,
        );
        final contentArea = Size(
          constraints.maxWidth - pagePadding.horizontal,
          (constraints.maxHeight - pagePadding.vertical).clamp(120.0, 5000.0),
        );
        final textScaler = MediaQuery.textScalerOf(context);
        final ts = textScaler.scale(1.0);
        final needRepaginate =
            _flatPages.isEmpty ||
            _lastPaginationVersion != _paginationVersion ||
            _lastPaginateSize != contentArea ||
            _lastPaginateFontSize != _fontSize ||
            ((_lastPaginateTextScale ?? ts) - ts).abs() > 0.01;
        if (needRepaginate) {
          _flatPages = _buildFlatPages(contentArea, textScaler);
          _clearPageWidgetCache();
          _lastPaginateSize = contentArea;
          _lastPaginateFontSize = _fontSize;
          _lastPaginateTextScale = ts;
          _lastPaginationVersion = _paginationVersion;
        }
        if (_flatPages.isEmpty)
          return Center(
            child: Text('暂无内容', style: TextStyle(color: fg)),
          );

        if (!_contentCache.containsKey(_currentIndex))
          _ensureChapterLoaded(_currentIndex);

        if (!_initialProgressApplied && _chapterProgress > 0) {
          final chapterPages = _flatPages
              .where((p) => p['chapter'] == _currentIndex)
              .toList();
          final loaded = chapterPages.any((p) => p['text'] != null);
          if (loaded && chapterPages.isNotEmpty) {
            final total = (chapterPages.last['totalInChapter'] as int).clamp(
              1,
              9999,
            );
            _currentPageInChapter =
                (_chapterProgress.clamp(0.0, 1.0) * (total - 1)).round().clamp(
                  0,
                  total - 1,
                );
            // 先算出目标页，实际跳转成功后再标记 applied（避免跳转失败后无法再恢复）
            final restoreTarget = _flatPages.indexWhere(
              (p) =>
                  p['chapter'] == _currentIndex &&
                  (p['pageInChapter'] as int) == _currentPageInChapter &&
                  p['text'] != null,
            );
            if (restoreTarget >= 0) {
              _flatPageIndex = restoreTarget;
              _restoreTargetComputed = true;
            }
            // 不在 build 中直接标记完成，交给 post-frame 跳转确认
          }
        }

        int targetFlat = _flatPageIndex.clamp(0, _flatPages.length - 1);
        final pendingEnd = _pendingGoToChapterEnd;
        if (pendingEnd != null) {
          final loaded =
              _contentCache[pendingEnd] != null &&
              _contentCache[pendingEnd] != _kLoadError;
          final chapterPages = _flatPages
              .where((p) => p['chapter'] == pendingEnd)
              .toList();
          final realPages = chapterPages
              .where((p) => p['text'] != null)
              .toList();
          if (loaded && realPages.isNotEmpty) {
            final last = _flatPages.lastIndexWhere(
              (p) => p['chapter'] == pendingEnd && p['text'] != null,
            );
            if (last >= 0) {
              targetFlat = last;
              _currentIndex = pendingEnd;
              _currentPageInChapter =
                  (_flatPages[last]['pageInChapter'] as int?) ?? 0;
              _pendingGoToChapterEnd = null;
            }
          }
        }
        final samePage = _pendingGoToChapterEnd == null
            ? _flatPages.indexWhere(
                (p) =>
                    p['chapter'] == _currentIndex &&
                    (p['pageInChapter'] as int) == _currentPageInChapter,
              )
            : -1;
        if (samePage >= 0) {
          // 恢复待应用时，_currentPageInChapter 可能还是旧值(0)，
          // 不能让它把刚计算出的 restore target 覆盖回第一页。
          if (_restoreTargetComputed && !_initialProgressApplied) {
            targetFlat = _flatPageIndex.clamp(0, _flatPages.length - 1);
          } else {
            targetFlat = samePage;
          }
        } else if (_pendingGoToChapterEnd == null) {
          final firstOfChapter = _flatPages.indexWhere(
            (p) => p['chapter'] == _currentIndex,
          );
          if (firstOfChapter >= 0) {
            // 恢复目标已计算（_restoreTargetComputed）或已应用时，
            // 保持 _flatPageIndex 指向的页，避免被重置回章节第一页。
            if (_restoreTargetComputed || _initialProgressApplied) {
              targetFlat = _flatPageIndex.clamp(0, _flatPages.length - 1);
            } else {
              targetFlat = firstOfChapter;
            }
          }
        }
        final restorePending =
            !_initialProgressApplied &&
            _chapterProgress > 0 &&
            _restoreTargetComputed;
        if (_turnMode == _ReaderTurnMode.simulation) {
          final needsJump =
              _turnableController.hasClients &&
              _turnableController.currentPageIndex != targetFlat;
          final prevPageIndex = _turnableController.hasClients
              ? _turnableController.currentPageIndex
              : _flatPageIndex;
          _flatPageIndex = targetFlat;
          if (needsJump || (restorePending && targetFlat > 0)) {
            void jumpWhenReady(int triesLeft) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                if (!_turnableController.hasClients) {
                  if (triesLeft > 0) jumpWhenReady(triesLeft - 1);
                  return;
                }
                final p = _flatPageIndex.clamp(0, _flatPages.length - 1);
                final cur = _turnableController.currentPageIndex;
                if (cur != p) {
                  final delta = p - cur;
                  if (delta == 1) {
                    _turnableController.nextPage();
                  } else if (delta == -1) {
                    _turnableController.previousPage();
                  } else {
                    _turnableController.jumpToPage(p);
                  }
                }
                // 与目标页对齐，避免后续 build 的 samePage 查找失败，
                // 从而把位置重置回章节第一页。
                _currentPageInChapter =
                    (_flatPages[p]['pageInChapter'] as int?) ?? _currentPageInChapter;
                if (restorePending && mounted && !_initialProgressApplied) {
                  _initialProgressApplied = true;
                  _restoreTargetComputed = false;
                  _saveHistory(_currentIndex, progress: _chapterProgress);
                }
              });
            }

            jumpWhenReady(20);
          } else if (restorePending && targetFlat == 0) {
            _initialProgressApplied = true;
            _restoreTargetComputed = false;
          }
        } else {
          if (_pageController != null && _pageController!.hasClients) {
            final currentPage =
                _pageController!.page?.round() ?? _flatPageIndex;
            if (currentPage != targetFlat) {
              _flatPageIndex = targetFlat;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted &&
                    _pageController != null &&
                    _pageController!.hasClients) {
                  final p = _flatPageIndex.clamp(0, _flatPages.length - 1);
                  final cur = _pageController!.page?.round() ?? -1;
                  if (cur != p) {
                    final delta = p - cur;
                    if (delta == 1 || delta == -1) {
                      _pageController!.animateToPage(
                        p,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                      );
                    } else {
                      _pageController!.jumpToPage(p);
                    }
                  }
                }
                final slideTargetIdx = _flatPageIndex.clamp(
                  0,
                  _flatPages.length - 1,
                );
                _currentPageInChapter =
                    (_flatPages[slideTargetIdx]['pageInChapter'] as int?) ??
                        _currentPageInChapter;
                if (restorePending && mounted && !_initialProgressApplied) {
                  _initialProgressApplied = true;
                  _restoreTargetComputed = false;
                  _saveHistory(_currentIndex, progress: _chapterProgress);
                }
              });
            } else {
              _flatPageIndex = targetFlat;
              if (restorePending) {
                _initialProgressApplied = true;
                _restoreTargetComputed = false;
              }
            }
          } else if (_pageController != null && !_pageController!.hasClients) {
            // 控制器存在但未 attach，记录目标并等待下一帧重试
            _flatPageIndex = targetFlat;
          } else {
            _flatPageIndex = targetFlat;
            _pageController ??= PageController(
              initialPage: targetFlat.clamp(0, _flatPages.length - 1),
            );
            if (restorePending) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                if (!_initialProgressApplied) {
                  _initialProgressApplied = true;
                  _restoreTargetComputed = false;
                  _saveHistory(_currentIndex, progress: _chapterProgress);
                }
              });
            }
          }
        }

        void onFlatPageChanged(int i) {
          if (i < 0 || i >= _flatPages.length) return;
          final page = _flatPages[i];
          final ci = page['chapter'] as int;
          final total = (page['totalInChapter'] as int).clamp(1, 9999);
          final inCh = (page['pageInChapter'] as int).clamp(0, total - 1);
          final goingBack = ci < _currentIndex;
          final contentLoaded =
              _contentCache[ci] != null && _contentCache[ci] != _kLoadError;
          if (goingBack && !contentLoaded) {
            _pendingGoToChapterEnd = ci;
            _ensureChapterLoaded(ci);
          } else {
            _pendingGoToChapterEnd = null;
          }
          final newProgress = total <= 1 ? 0.0 : inCh / (total - 1);
          final changed =
              _flatPageIndex != i ||
              _currentPageInChapter != inCh ||
              _currentIndex != ci ||
              (_chapterProgress - newProgress).abs() > 0.001;
          if (!changed) {
            _ensureChapterLoaded(ci);
            return;
          }
          final prevChapter = _currentIndex;
          final chapterAdvanced = ci > prevChapter;
          final restorePendingSameChapter =
              (!_initialProgressApplied || _restoreTargetComputed) &&
              _chapterProgress > 0.01 &&
              ci == prevChapter;
          // 恢复未完成/刚完成但目标页尚未稳定时，忽略同章节的初始 0 页事件。
          // 这类事件会把位置和进度都写回 0，表现为“闪到记录位置后回到第一页”。
          if (restorePendingSameChapter &&
              newProgress <= 0.001 &&
              _flatPageIndex != i) {
            _ensureChapterLoaded(ci);
            return;
          }
          final bool landedRestore =
              _restoreTargetComputed && ci == prevChapter && newProgress > 0.001;
          setState(() {
            _flatPageIndex = i;
            _currentPageInChapter = inCh;
            _currentIndex = ci;
            if (landedRestore) {
              _restoreTargetComputed = false;
              _initialProgressApplied = true;
            }
            if (_dragChapterProgress == null) {
              // 恢复未完成时，初始页0不要覆盖待恢复的章节进度；
              // 但切换到新章节时应采用该新章节的页进度。
              if (_initialProgressApplied ||
                  newProgress > 0.001 ||
                  _chapterProgress <= 0.01 ||
                  ci != prevChapter) {
                _chapterProgress = newProgress;
              }
            }
          });
          _saveHistory(ci, progress: _chapterProgress);
          _ensureChapterLoaded(ci);
          if (chapterAdvanced) {
            _adScheduler.onChapterCompleted(chapterIndex: prevChapter);
            unawaited(
              _adScheduler.tryShowAtPausePoint(reason: 'novel_chapter_end'),
            );
          }
          // 触发式懒加载：仅接近章节末尾时加载下一章（N+1），不提前全量加载
          if (contentLoaded && total - inCh <= 3) {
            final next = ci + 1;
            if (next < _chapters.length &&
                !_contentCache.containsKey(next) &&
                !_loadingChapters.contains(next)) {
              unawaited(_ensureChapterLoaded(next));
            }
          }
        }

        Widget buildFlatPage(int idx) {
          if (idx < 0 || idx >= _flatPages.length) {
            return RepaintBoundary(child: Container(color: _bgColor(context)));
          }
          final page = _flatPages[idx];
          final ci = page['chapter'] as int;
          final text = page['text'] as String?;
          final title = page['title'] as String? ?? '';
          final showTitle = page['showTitle'] == true;
          final isError = page['error'] == true;
          if (text == null && !isError && !_loadingChapters.contains(ci)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _ensureChapterLoaded(ci);
            });
          }

          final cacheKey =
              'v$_paginationVersion|s${_lastPaginateSize?.width.toStringAsFixed(0)}x${_lastPaginateSize?.height.toStringAsFixed(0)}|f$_fontSize|ts${(_lastPaginateTextScale ?? 1.0).toStringAsFixed(2)}|bg${_bgMode.name}|c${_customBg.toARGB32()}|fg${fg.toARGB32()}|$idx|$ci|${page['pageInChapter']}|$showTitle|${text?.hashCode ?? (isError ? -1 : 0)}|${title.hashCode}';
          final cached = _pageWidgetCache[cacheKey];
          if (cached != null) return cached;

          final built = RepaintBoundary(
            child: ClipRect(
              child: Container(
                color: _bgColor(context),
                padding: pagePadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showTitle)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          title.isNotEmpty ? title : _chapterTitle(ci),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: _fontSize + 2,
                            height: 1.35,
                            fontWeight: FontWeight.w700,
                            color: fg,
                          ),
                        ),
                      ),
                    Expanded(
                      child: text == null
                          ? Center(
                              child: isError
                                  ? GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        _contentCache.remove(ci);
                                        _clearPageWidgetCache();
                                        _ensureChapterLoaded(ci);
                                        if (mounted) setState(() {});
                                      },
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '正文加载失败，请检查网络或切换线路',
                                            style: TextStyle(
                                              color: fg.withValues(alpha: 0.7),
                                              fontSize: 14,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            '点击重试',
                                            style: TextStyle(
                                              color: fg,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : CircularProgressIndicator(color: fg),
                            )
                          : SingleChildScrollView(
                              physics: const NeverScrollableScrollPhysics(),
                              child: Text(
                                text,
                                style: TextStyle(
                                  fontSize: _fontSize,
                                  height: 1.8,
                                  color: fg,
                                ),
                                softWrap: true,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
          _pageWidgetCache[cacheKey] = built;
          if (_pageWidgetCache.length > 120) {
            final keys = _pageWidgetCache.keys
                .take(_pageWidgetCache.length - 80)
                .toList();
            for (final k in keys) {
              _pageWidgetCache.remove(k);
            }
          }
          return built;
        }

        if (_turnMode == _ReaderTurnMode.simulation) {
          return ColoredBox(
            color: _bgColor(context),
            child: Stack(
              fit: StackFit.expand,
              children: [
                TurnablePage(
                  key: ValueKey(
                    'novel_turn_${_lastPaginationVersion}_${_flatPages.length}_${_lastPaginateSize?.width.toStringAsFixed(0)}_${_lastPaginateSize?.height.toStringAsFixed(0)}',
                  ),
                  controller: _turnableController,
                  pageCount: _flatPages.length,
                  pageViewMode: PageViewMode.single,
                  aspectRatio: constraints.maxWidth / constraints.maxHeight,
                  autoResponseSize: true,
                  settings: FlipSettings(
                    startPageIndex: _flatPageIndex.clamp(
                      0,
                      (_flatPages.length - 1).clamp(0, 999999),
                    ),
                    pageViewMode: PageViewMode.single,
                    drawShadow: false,
                    showPageEdges: false,
                    showCenterShadow: false,
                    pageBackgroundColor: _bgColor(context),
                    flippingTime: 450,
                    cornerTriggerAreaSize: 0,
                    swipeDistance: 60,
                    showPageCorners: false,
                    usePortrait: true,
                  ),
                  onPageChanged: (leftIndex, _) => onFlatPageChanged(leftIndex),
                  builder: (context, index, box) => buildFlatPage(index),
                ),
                // 点击区域覆盖：中间唤起菜单，左右翻页；不阻挡拖拽
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTapUp: _handleReaderTap,
                  ),
                ),
              ],
            ),
          );
        }

        return PageView.builder(
          controller: _pageController,
          physics: const BouncingScrollPhysics(parent: PageScrollPhysics()),
          itemCount: _flatPages.length,
          allowImplicitScrolling: false,
          clipBehavior: Clip.hardEdge,
          onPageChanged: onFlatPageChanged,
          itemBuilder: (context, i) {
            final pageWidget = buildFlatPage(i);
            Widget wrap(Widget child) {
              if (_turnMode == _ReaderTurnMode.cover) {
                return AnimatedBuilder(
                  animation: _pageController!,
                  builder: (context, c) {
                    double pagePos = _flatPageIndex.toDouble();
                    if (_pageController!.position.haveDimensions)
                      pagePos = _pageController!.page ?? pagePos;
                    final delta = pagePos - i;
                    if (delta > 0 && delta <= 1) {
                      return Transform.translate(
                        offset: Offset(
                          delta * MediaQuery.of(context).size.width,
                          0,
                        ),
                        child: c,
                      );
                    }
                    return c!;
                  },
                  child: child,
                );
              }
              return child;
            }

            return wrap(pageWidget);
          },
        );
      },
    );
  }

  Widget _buildContinuousReader(Color fg) {
    if (_chapters.isEmpty)
      return Center(
        child: Text('暂无章节', style: TextStyle(color: fg)),
      );
    final safeTop = MediaQuery.viewPaddingOf(context).top;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(20, 24 + safeTop, 20, 40 + safeBottom),
      itemCount: _chapters.length,
      itemBuilder: (context, i) {
        _chapterKeys.putIfAbsent(i, () => GlobalKey());
        final content = _contentCache[i];
        final isCurrentOrNext = (i - _currentIndex).abs() <= 1;
        final loading =
            content == null &&
            (_loadingChapters.contains(i) || isCurrentOrNext);
        if (content == null &&
            isCurrentOrNext &&
            !_loadingChapters.contains(i)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _ensureChapterLoaded(i);
          });
        }
        return Container(
          key: _chapterKeys[i],
          padding: EdgeInsets.only(bottom: i == _chapters.length - 1 ? 40 : 56),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _chapterTitle(i),
                style: TextStyle(
                  fontSize: _fontSize + 2,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              const SizedBox(height: 14),
              if (content == _kLoadError)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        _contentCache.remove(i);
                        _ensureChapterLoaded(i);
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '正文加载失败，请检查网络或切换线路',
                            style: TextStyle(
                              color: fg.withValues(alpha: 0.7),
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '点击重试',
                            style: TextStyle(
                              color: fg,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (content != null)
                Builder(
                  builder: (context) {
                    final formatted = _applyFirstLineIndent(
                      content.isEmpty ? '(本章暂无内容)' : content,
                      chapterTitle: _chapterTitle(i),
                    );
                    final paragraphs = formatted
                        .split('\n')
                        .where((e) => e.trim().isNotEmpty)
                        .toList();
                    final gap = (_fontSize * 0.65).clamp(8.0, 22.0);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var pi = 0; pi < paragraphs.length; pi++) ...[
                          Text(
                            paragraphs[pi],
                            textAlign: TextAlign.justify,
                            style: TextStyle(
                              fontSize: _fontSize,
                              height: 1.75,
                              color: fg,
                            ),
                          ),
                          if (pi != paragraphs.length - 1)
                            SizedBox(height: gap),
                        ],
                      ],
                    );
                  },
                )
              else if (loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator(color: fg)),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      '上滑继续加载',
                      style: TextStyle(
                        color: fg.withValues(alpha: 0.45),
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              if (i < _chapters.length - 1)
                Padding(
                  padding: const EdgeInsets.only(top: 32),
                  child: Divider(color: fg.withValues(alpha: 0.12), height: 1),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _topOverlay(Color fg, Color bg) {
    final isDark = bg.computeLuminance() < 0.5;
    final barBg = isDark ? bg.withValues(alpha: 0.96) : Colors.white;
    final barFg = isDark ? Colors.white : Colors.black87;
    return Container(
      color: barBg,
      padding: EdgeInsets.fromLTRB(
        8,
        MediaQuery.paddingOf(context).top + 4,
        12,
        8,
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: barFg,
              size: 22,
            ),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: _favoriteBusy ? null : _toggleFavorite,
            icon: Icon(
              _favorite
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              color: barFg,
              size: 20,
            ),
            label: Text('加入书架', style: TextStyle(color: barFg, fontSize: 14)),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
          ),
          IconButton(
            onPressed: _downloadNovel,
            icon: Icon(Icons.download_rounded, color: barFg, size: 22),
          ),
        ],
      ),
    );
  }

  Widget _bottomOverlay(Color fg, Color bg) {
    final isDark = bg.computeLuminance() < 0.5;
    final barBg = isDark ? bg.withValues(alpha: 0.96) : Colors.white;
    final barFg = isDark ? Colors.white : Colors.black87;
    return Container(
      color: barBg,
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        12,
        MediaQuery.paddingOf(context).bottom + 10,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              TextButton(
                onPressed: _currentIndex > 0 ? () => _goChapter(-1) : null,
                child: Text(
                  '上一章',
                  style: TextStyle(
                    color: barFg.withValues(alpha: _currentIndex > 0 ? 1 : 0.4),
                    fontSize: 13,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        activeTrackColor: barFg.withValues(alpha: 0.85),
                        inactiveTrackColor: barFg.withValues(alpha: 0.2),
                        thumbColor: Colors.white,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                          elevation: 2,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                      ),
                      child: Slider(
                        value: (_dragChapterProgress ?? _chapterProgress).clamp(
                          0.0,
                          1.0,
                        ),
                        min: 0,
                        max: 1,
                        onChanged: _chapters.isEmpty
                            ? null
                            : (v) {
                                // 拖动时只更新 UI，松手再跳转（避免卡顿）
                                setState(() => _dragChapterProgress = v);
                              },
                        onChangeEnd: _chapters.isEmpty
                            ? null
                            : (v) {
                                setState(() => _dragChapterProgress = null);
                                _seekChapterProgress(v);
                              },
                      ),
                    ),
                    Text(
                      '${((_dragChapterProgress ?? _chapterProgress).clamp(0.0, 1.0) * 100).round()}% · 本章进度',
                      style: TextStyle(
                        fontSize: 11,
                        color: barFg.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _currentIndex < _chapters.length - 1
                    ? () => _goChapter(1)
                    : null,
                child: Text(
                  '下一章',
                  style: TextStyle(
                    color: barFg.withValues(
                      alpha: _currentIndex < _chapters.length - 1 ? 1 : 0.4,
                    ),
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _bottomMenuItem(Icons.menu_rounded, '目录', _openCatalog, barFg),
              _bottomMenuItem(
                Icons.swap_horiz_rounded,
                '换源',
                _switchSource,
                barFg,
              ),
              _bottomMenuItem(
                Icons.settings_outlined,
                '设置',
                _openSettings,
                barFg,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bottomMenuItem(
    IconData icon,
    String label,
    VoidCallback onTap,
    Color fg,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: fg, size: 24),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(color: fg, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

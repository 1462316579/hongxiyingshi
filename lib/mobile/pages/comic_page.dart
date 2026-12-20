import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:volume_controller/volume_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_config.dart';
import '../core/api/mobile_api.dart';
import '../reference/models/reading_ad_scheduler.dart';
import '../reference/ads/ads_config.dart';
import '../core/reader_settings.dart';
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

/// 漫画列表。
class ComicPage extends StatefulWidget {
  const ComicPage({super.key, this.asTab = false});

  final bool asTab;

  @override
  State<ComicPage> createState() => _ComicPageState();
}

class _ComicPageState extends State<ComicPage> {
  @override
  Widget build(BuildContext context) {
    return ModuleContentList(
      title: '漫画',
      mid: 12,
      asTab: widget.asTab,
      showFeatured: false,
      onItemTap: (item) {
        final id = asInt(item['manga_id'] ?? item['id']);
        if (id <= 0) return;
        openGlassPage(
          context,
          ComicReaderPage(
            mangaId: id,
            title: asString(item['manga_name'] ?? item['name'] ?? '漫画'),
            cover: asString(item['manga_pic'] ?? item['pic'] ?? item['cover']),
          ),
        );
      },
    );
  }
}

/// 漫画详情(简介 + 线路 + 章节列表)。
class ComicDetailPage extends StatefulWidget {
  const ComicDetailPage({
    super.key,
    required this.mangaId,
    required this.title,
  });

  final int mangaId;
  final String title;

  @override
  State<ComicDetailPage> createState() => _ComicDetailPageState();
}

class _ComicDetailPageState extends State<ComicDetailPage> {
  final _api = MobileApi.instance;
  Map<String, dynamic>? _detail;
  List<ContentChapterSource> _sources = const [];
  int _sourceIndex = 0;
  bool _loading = true;
  String? _error;
  bool _reversed = false;
  int _loadGeneration = 0;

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
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await _api.fetchComicDetail(widget.mangaId);
      final c = await _api.fetchComicChapters(widget.mangaId);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _detail = d;
        _sources = parseChapterSources(
          c,
          fallbackUnit: '话',
          baseUrl: _api.baseUrl,
        );
        _sourceIndex = 0;
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  void _shareComic() {
    showMediaShareSheet(
      context: context,
      title: _name,
      posterUrl: _api.imageUrl(_pic),
      shareUrl: '${_api.baseUrl}/v1/comic/detail?manga_id=${widget.mangaId}',
    );
  }

  Future<void> _downloadComic() async {
    if (!Session.instance.isLoggedIn) {
      if (!mounted) return;
      LoginPage.open(context);
      return;
    }
    var added = 0;
    final source = _sources.isNotEmpty
        ? _sources[_sourceIndex.clamp(0, _sources.length - 1)]
        : null;
    for (final chapter in _chapters) {
      final resolved = await _api.resolvePlayDetailed(
        chapter.url,
        customParseUrl: (source?.parse.trim().isNotEmpty ?? false)
            ? source?.parse
            : null,
        needsParse: true,
        from: source?.from ?? '',
        module: 'comic',
        mid: AppConfig.comicMid,
      );
      final resolvedValue = resolved.content.trim().isNotEmpty
          ? resolved.content
          : (resolved.url.trim().isNotEmpty ? resolved.url : chapter.url);
      final images = parseChapterImages(resolvedValue)
          .map(_api.imageUrl)
          .toList(growable: false);
      if (images.isEmpty) continue;
      DownloadManager().addAndStartTask(
        vodId: widget.mangaId.toString(),
        vodName: _name,
        vodPic: _pic,
        url: images.first,
        referer: '',
        episode: chapter.name,
        forceFormat: '',
        mid: AppConfig.comicMid,
        contentType: 'comic',
        assetUrls: images,
      );
      added++;
    }
    if (mounted) {
      showGlassMessage(context, added == 0 ? '暂无可下载章节' : '已添加 $added 话到下载');
    }
  }

  String get _name =>
      asString(_detail?['manga_name'] ?? _detail?['name'], widget.title);

  String get _author =>
      asString(_detail?['manga_author'] ?? _detail?['author']);

  String get _blurb => asString(_detail?['manga_blurb'] ?? _detail?['blurb']);

  String get _pic => asString(_detail?['manga_pic'] ?? _detail?['pic']);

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
                IconButton(
                  onPressed: _downloadComic,
                  tooltip: '下载',
                  icon: const Icon(
                    Icons.download_rounded,
                    color: GlassPalette.ink,
                  ),
                ),
                IconButton(
                  onPressed: _shareComic,
                  tooltip: '分享',
                  icon: const Icon(
                    Icons.share_rounded,
                    color: GlassPalette.ink,
                  ),
                ),
                GlassIconButton(
                  icon: Icons.swap_vert_rounded,
                  size: 40,
                  iconSize: 18,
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
        AdsManager.instance.drawAdWidget(
          width: MediaQuery.of(context).size.width - 36,
          height: 180,
        ),
        if (_sources.length > 1) ...[
          const SizedBox(height: 14),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _sources.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) => GlassPill(
                label: _sources[index].label,
                selected: index == _sourceIndex,
                onTap: () => setState(() => _sourceIndex = index),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          '目录 · ${_chapters.length} 话',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: GlassPalette.ink,
          ),
        ),
        const SizedBox(height: 10),
        if (chapters.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: GlassEmpty(message: '暂无章节'),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.2,
            ),
            itemCount: chapters.length,
            itemBuilder: (context, index) {
              return GlassPill(
                label: chapters[index].name,
                onTap: () => _openReader(
                  _reversed ? _chapters.length - 1 - index : index,
                ),
              );
            },
          ),
      ],
    );
  }

  void _openReader(int index) {
    if (index < 0 || index >= _chapters.length) return;
    // 不在打开时写入 0 页进度，避免覆盖已有阅读进度；阅读器内会按实际进度保存。
    openGlassPage(
      context,
      ComicReaderPage(
        title: _name,
        sources: _sources,
        sourceIndex: _sourceIndex,
        initialIndex: index,
        mangaId: widget.mangaId,
        cover: _pic,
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
                        Icons.auto_stories_rounded,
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

/// 漫画阅读页(垂直滚动 + 章节切换)。
class ComicReaderPage extends StatefulWidget {
  const ComicReaderPage({
    super.key,
    required this.title,
    this.sources = const [],
    this.sourceIndex = 0,
    this.initialIndex = 0,
    this.initialPage = 0,
    this.mangaId = 0,
    this.cover = '',
  });

  final String title;
  final List<ContentChapterSource> sources;
  final int sourceIndex;
  final int initialIndex;
  final int initialPage;
  final int mangaId;
  final String cover;

  @override
  State<ComicReaderPage> createState() => _ComicReaderPageState();
}

class _ComicReaderPageState extends State<ComicReaderPage> {
  static const MethodChannel _mediaChannel = MethodChannel('idsfun/media');
  static const MethodChannel _volumeChannel = MethodChannel(
    'idsfun/volume_key',
  );
  final _api = MobileApi.instance;
  final _scrollController = ScrollController();
  late final PageController _pageController;
  ReaderSettings _readerSettings = ReaderSettings();
  late List<ContentChapterSource> _sources;
  late int _sourceIndex;
  late int _index;
  List<String> _images = const [];
  bool _loading = true;
  String? _error;
  int _loadGeneration = 0;
  bool _controlsVisible = false;
  String _cover = '';
  int _verticalIndex = 0;
  double? _dragPage; // null=未拖动；拖动时暂存页码，松手再跳转
  bool _pendingGoToEnd = false;
  bool _chapterSwitching = false;
  double? _savedVolume; // 翻页基线音量
  double? _restoreVolume; // 离开阅读/打开菜单时恢复的真实音量
  bool _volumeKeyHandling = false;
  bool _volumeKeyPaging = true;
  bool _keepScreenOn = true;
  int _initialPage = 0;
  bool _initialPageApplied = false;

  static const _kComicVolumeKeyPaging = 'comic_volume_key_paging';
  static const _kComicKeepScreenOn = 'comic_keep_screen_on';

  late final ReadingAdScheduler _adScheduler = ReadingAdScheduler(
    chapterInterval: AdsConfig.adComicChapterInterval,
    minIntervalSeconds: AdsConfig.adReadMinIntervalSeconds,
    maxPerSession: AdsConfig.adReadMaxPerSession,
  );
  DateTime _lastVolumeTurnAt = DateTime.fromMillisecondsSinceEpoch(0);
  final Map<int, List<String>> _chapterImagesCache = {};
  int? _preloadingChapterIndex;

  List<ContentChapter> get _chapters => _sources.isEmpty
      ? const []
      : _sources[_sourceIndex.clamp(0, _sources.length - 1)].chapters;

  ContentChapter? get _chapter => _chapters.isEmpty
      ? null
      : _chapters[_index.clamp(0, _chapters.length - 1)];

  bool get _volumeKeyPagingActive => _volumeKeyPaging && !_controlsVisible;

  Future<void> _syncNativeVolumeKeyPaging() async {
    try {
      await _volumeChannel.invokeMethod(
        'setVolumeKeyPagingEnabled',
        _volumeKeyPagingActive,
      );
    } catch (_) {}
  }

  Future<void> _handleNativeVolumeKey(MethodCall call) async {
    if (!_volumeKeyPagingActive || !mounted) return;
    if (call.method == 'onVolumeDown') {
      _volumeTurn(next: true);
    } else if (call.method == 'onVolumeUp') {
      _volumeTurn(next: false);
    }
  }

  Future<void> _prepareVolumePagingBaseline() async {
    if (!_volumeKeyPaging || _controlsVisible) return;
    try {
      final v = await VolumeController.instance.getVolume();
      if (!mounted) return;
      _restoreVolume ??= v;
      var baseline = v;
      // 边缘音量时无法继续上/下调，挪到中间作为翻页基线（退出时恢复真实音量）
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

  void _setControlsVisible(bool visible) {
    if (_controlsVisible == visible) return;
    setState(() => _controlsVisible = visible);
    _syncNativeVolumeKeyPaging();
    if (visible) {
      // 菜单显示时恢复系统音量控制
      final restore = _restoreVolume ?? _savedVolume;
      if (restore != null) {
        _volumeKeyHandling = true;
        VolumeController.instance.setVolume(restore);
        Future.delayed(const Duration(milliseconds: 120), () {
          if (mounted) _volumeKeyHandling = false;
        });
      }
    } else {
      // 进入阅读时刷新基准音量
      unawaited(_prepareVolumePagingBaseline());
    }
  }

  @override
  void initState() {
    super.initState();
    _sources = widget.sources;
    _sourceIndex = widget.sourceIndex;
    _index = widget.initialIndex;
    _cover = widget.cover;
    _pageController = PageController();
    _scrollController.addListener(_onVerticalScroll);
    _volumeChannel.setMethodCallHandler(_handleNativeVolumeKey);
    HardwareKeyboard.instance.addHandler(_handleVolumeKey);
    VolumeController.instance.showSystemUI = false;
    VolumeController.instance.addListener(
      _onVolumeChanged,
      fetchInitialVolume: true,
    );
    VolumeController.instance
        .getVolume()
        .then((v) {
          if (!mounted) return;
          _savedVolume = v;
          _restoreVolume ??= v;
        })
        .catchError((_) {});
    _loadReaderSettings();
    _bootstrap();
    _syncNativeVolumeKeyPaging();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncNativeVolumeKeyPaging();
      unawaited(_prepareVolumePagingBaseline());
    });
  }

  Future<void> _resolveComicResume() async {
    final hasExplicitPage = widget.initialPage > 0;
    if (hasExplicitPage) return;
    try {
      await legacy_user.UserStore().loadWatchHistory();
      // 精确匹配：有传入章节号时只采用该章节的记录；
      // 否则取该作品的第一条记录。
      legacy_user.WatchHistoryItem? local;
      for (final h in legacy_user.UserStore().watchHistory) {
        if (h.mid != AppConfig.comicMid ||
            h.videoId != widget.mangaId.toString()) {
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
      int page;
      if (widget.initialIndex > 0) {
        idx = widget.initialIndex;
        page = local != null ? local.positionSeconds : 0;
      } else if (local != null) {
        idx = local.episodeIndex;
        page = local.positionSeconds;
      } else {
        idx = _index;
        page = 0;
      }
      if (page <= 0) {
        try {
          final server = await _api.fetchHistoryItem(
            vodId: widget.mangaId,
            mid: AppConfig.comicMid,
            episodeIndex: idx > 0 ? idx : null,
          );
          if (server != null &&
              ((idx > 0 && server.episodeIndex == idx) || idx <= 0) &&
              (server.progress > 0 || server.episodeIndex > 0)) {
            idx = server.episodeIndex;
            page = server.progress;
          }
        } catch (_) {}
      }
      if (!mounted) return;
      if (idx != _index || page != _initialPage) {
        setState(() {
          _index = idx;
          _initialPage = page;
          _initialPageApplied = false;
        });
      }
    } catch (_) {}
  }

  Future<void> _bootstrap() async {
    await legacy_user.UserStore().loadWatchHistory();
    if (_sources.isNotEmpty) {
      await _resolveComicResume();
      _load();
      return;
    }
    if (widget.mangaId <= 0) {
      setState(() {
        _loading = false;
        _error = '缺少漫画信息';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.fetchComicDetail(widget.mangaId),
        _api.fetchComicChapters(widget.mangaId),
      ]);
      if (!mounted) return;
      final detail = results[0] as dynamic;
      final chaptersRaw = results[1] as dynamic;
      final sources = parseChapterSources(
        chaptersRaw,
        fallbackUnit: '话',
        baseUrl: _api.baseUrl,
      );
      final pic = asString(
        detail['manga_pic'] ??
            detail['art_pic'] ??
            detail['pic'] ??
            widget.cover,
      );
      var idx = widget.initialIndex;
      var initialPage = widget.initialPage;
      if (idx == 0 && initialPage <= 0) {
        for (final h in legacy_user.UserStore().watchHistory) {
          if (h.mid == AppConfig.comicMid &&
              h.videoId == widget.mangaId.toString()) {
            idx = h.episodeIndex;
            initialPage = h.positionSeconds;
            break;
          }
        }
      } else if (initialPage <= 0) {
        // 传了章节但没传页码时，尝试补页码
        for (final h in legacy_user.UserStore().watchHistory) {
          if (h.mid == AppConfig.comicMid &&
              h.videoId == widget.mangaId.toString() &&
              h.episodeIndex == idx) {
            initialPage = h.positionSeconds;
            break;
          }
        }
      }
      if (initialPage <= 0) {
        try {
          final server = await _api.fetchHistoryItem(
            vodId: widget.mangaId,
            mid: AppConfig.comicMid,
            episodeIndex: idx > 0 ? idx : null,
          );
          if (server != null &&
              (server.progress > 0 || (idx == 0 && server.episodeIndex > 0))) {
            if (idx == 0) idx = server.episodeIndex;
            if (server.progress > 0) initialPage = server.progress;
          }
        } catch (_) {}
      }
      final total = sources.isEmpty ? 0 : sources[0].chapters.length;
      if (total > 0) idx = idx.clamp(0, total - 1);
      setState(() {
        _sources = sources;
        _sourceIndex = 0;
        _index = idx;
        _cover = pic;
        _initialPage = initialPage;
        _initialPageApplied = false;
      });
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  bool _handleVolumeKey(KeyEvent event) {
    if (!_volumeKeyPaging || _controlsVisible) return false;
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
    if (!mounted || !_volumeKeyPaging || _controlsVisible) {
      _savedVolume ??= v;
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
    final next = v < saved;
    _volumeKeyHandling = true;
    VolumeController.instance.setVolume(saved);
    Future.delayed(const Duration(milliseconds: 120), () {
      if (mounted) _volumeKeyHandling = false;
    });
    _volumeTurn(next: next);
  }

  void _volumeTurn({required bool next}) {
    final now = DateTime.now();
    if (now.difference(_lastVolumeTurnAt).inMilliseconds < 300) return;
    _lastVolumeTurnAt = now;
    if (_readerSettings.pageTurn == ReaderPageTurn.vertical) {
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
      if (_pageController.hasClients) {
        final page = _pageController.page?.round() ?? _currentPage;
        if (next) {
          if (page < _images.length - 1) {
            _pageController.nextPage(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            );
          } else {
            _goChapter(1);
          }
        } else {
          if (page > 0) {
            _pageController.previousPage(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            );
          } else {
            _goChapter(-1, goToEnd: true);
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
      _volumeChannel.setMethodCallHandler(null);
      _volumeChannel.invokeMethod('setVolumeKeyPagingEnabled', false);
    } catch (_) {}
    final restore = _restoreVolume ?? _savedVolume;
    if (restore != null) {
      try {
        VolumeController.instance.setVolume(restore);
      } catch (_) {}
    }
    HardwareKeyboard.instance.removeHandler(_handleVolumeKey);
    VolumeController.instance.removeListener();
    _scrollController.removeListener(_onVerticalScroll);
    _scrollController.dispose();
    _pageController.dispose();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    super.dispose();
  }

  Future<List<String>> _resolveChapterImages(ContentChapter chapter) async {
    final source = _sources.isNotEmpty
        ? _sources[_sourceIndex.clamp(0, _sources.length - 1)]
        : null;
    final resolved = await _api.resolvePlayDetailed(
      chapter.url,
      customParseUrl: (source?.parse.trim().isNotEmpty ?? false)
          ? source?.parse
          : null,
      // 漫画章节常为加密 token 链接，优先走解析接口拿图片列表
      needsParse: true,
      from: source?.from ?? '',
      module: 'comic',
      mid: AppConfig.comicMid,
    );
    String raw;
    if (resolved.content.trim().isNotEmpty) {
      raw = resolved.content;
    } else if (resolved.url.trim().isNotEmpty) {
      raw = resolved.url;
    } else if (resolved.sniffUrl.trim().isNotEmpty && !resolved.sniff) {
      raw = resolved.sniffUrl;
    } else {
      raw = chapter.url;
    }
    if (raw.startsWith('http://') && !_looksLikeImage(raw)) {
      raw = await _api.fetchText(raw);
    }
    var images = parseChapterImages(raw)
        .map((e) => _api.imageUrl(e))
        .where((e) => e.startsWith('http://') || e.startsWith('https://'))
        .toList(growable: false);
    if (images.isEmpty) {
      final trimmed = raw.trim();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map && decoded['data'] is List) {
            images = (decoded['data'] as List)
                .map((e) => e.toString())
                .where(
                  (e) => e.startsWith('http://') || e.startsWith('https://'),
                )
                .map((e) => _api.imageUrl(e))
                .toList(growable: false);
          }
        } catch (_) {}
      }
    }
    if (images.isEmpty) {
      final fallback = await _resolveChapterClientSide(chapter.url);
      if (fallback.trim().isNotEmpty) {
        images = parseChapterImages(fallback)
            .map((e) => _api.imageUrl(e))
            .where((e) => e.startsWith('http://') || e.startsWith('https://'))
            .toList(growable: false);
      }
    }
    return images;
  }

  void _maybePreloadNextChapter(int currentImageIndex) {
    if (_images.isEmpty) return;
    if (_images.length - currentImageIndex > 3) return;
    _preloadChapterByIndex(_index + 1);
  }

  Future<void> _precacheAllImages(List<String> urls) async {
    if (!mounted || urls.isEmpty) return;
    const batch = 4;
    for (var i = 0; i < urls.length; i += batch) {
      if (!mounted) return;
      final chunk = urls.skip(i).take(batch).toList(growable: false);
      await Future.wait(
        chunk.map(
          (u) => precacheImage(
            CachedNetworkImageProvider(u),
            context,
          ).catchError((_) {}),
        ),
      );
    }
  }

  void _preloadChapterByIndex(int next, {bool precacheAll = true}) {
    if (next < 0 || next >= _chapters.length) return;
    final cached = _chapterImagesCache[next];
    if (cached != null && cached.isNotEmpty) {
      if (precacheAll && mounted) {
        // ignore: discarded_futures
        _precacheAllImages(cached);
      }
      return;
    }
    if (_preloadingChapterIndex == next) return;
    _preloadingChapterIndex = next;
    () async {
      try {
        final chapter = _chapters[next];
        if (chapter.url.trim().isEmpty) return;
        final images = await _resolveChapterImages(chapter);
        if (images.isEmpty) return;
        _chapterImagesCache[next] = images;
        _pruneChapterCache();
        if (mounted && precacheAll) {
          await _precacheAllImages(images);
        }
      } catch (_) {
      } finally {
        if (_preloadingChapterIndex == next) _preloadingChapterIndex = null;
      }
    }();
  }

  void _pruneChapterCache() {
    final keep = <int>{_index - 1, _index, _index + 1, _index + 2};
    final removeKeys = _chapterImagesCache.keys
        .where((k) => !keep.contains(k))
        .toList(growable: false);
    for (final k in removeKeys) {
      final urls = _chapterImagesCache.remove(k) ?? const <String>[];
      for (final u in urls.take(24)) {
        // best-effort 释放图片缓存
        CachedNetworkImage.evictFromCache(u);
      }
    }
  }

  Future<void> _loadReaderSettings() async {
    final settings = await ReaderSettings.load();
    bool volumeKeyPaging = _volumeKeyPaging;
    bool keepScreenOn = _keepScreenOn;
    try {
      final prefs = await SharedPreferences.getInstance();
      volumeKeyPaging =
          prefs.getBool(_kComicVolumeKeyPaging) ?? _volumeKeyPaging;
      keepScreenOn = prefs.getBool(_kComicKeepScreenOn) ?? _keepScreenOn;
    } catch (_) {}
    // 漫画不使用仿真翻页
    if (settings.pageTurn == ReaderPageTurn.simulation) {
      settings.pageTurn = ReaderPageTurn.cover;
    }
    if (mounted) {
      setState(() {
        _readerSettings = settings;
        _volumeKeyPaging = volumeKeyPaging;
        _keepScreenOn = keepScreenOn;
      });
      _applyKeepScreenOn();
      _syncNativeVolumeKeyPaging();
    }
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

  Future<void> _saveComicReaderPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kComicVolumeKeyPaging, _volumeKeyPaging);
      await prefs.setBool(_kComicKeepScreenOn, _keepScreenOn);
    } catch (_) {}
  }

  Future<void> _openReaderSettings() async {
    final settings = ReaderSettings(
      pageTurn: _readerSettings.pageTurn == ReaderPageTurn.simulation
          ? ReaderPageTurn.cover
          : _readerSettings.pageTurn,
      japaneseMode: false,
    );
    var volumeKeyPaging = _volumeKeyPaging;
    var keepScreenOn = _keepScreenOn;

    await showGlassSheet<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '阅读设置',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: GlassPalette.ink,
                ),
              ),
              const SizedBox(height: 14),
              const Text('翻页', style: TextStyle(color: GlassPalette.inkSoft)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in const [
                    (ReaderPageTurn.cover, '覆盖'),
                    (ReaderPageTurn.smooth, '平移'),
                    (ReaderPageTurn.vertical, '上下'),
                  ])
                    ChoiceChip(
                      label: Text(e.$2),
                      selected: settings.pageTurn == e.$1,
                      onSelected: (_) async {
                        final prevMode = _readerSettings.pageTurn;
                        final currentPage = _currentPage.clamp(
                          0,
                          _images.isEmpty ? 0 : _images.length - 1,
                        );
                        setSheetState(() => settings.pageTurn = e.$1);
                        await settings.save();
                        if (!mounted) return;
                        setState(() {
                          _readerSettings = settings;
                          _verticalIndex = currentPage;
                          _dragPage = null;
                        });
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          if (settings.pageTurn == ReaderPageTurn.vertical) {
                            if (_scrollController.hasClients) {
                              final max =
                                  _scrollController.position.maxScrollExtent;
                              final denom = (_images.length - 1).clamp(
                                1,
                                999999,
                              );
                              final target = (currentPage / denom) * max;
                              _scrollController.jumpTo(target.clamp(0.0, max));
                            }
                          } else if (prevMode == ReaderPageTurn.vertical ||
                              _pageController.hasClients) {
                            if (_pageController.hasClients) {
                              _pageController.jumpToPage(currentPage);
                            } else {
                              WidgetsBinding.instance.addPostFrameCallback((
                                __,
                              ) {
                                if (mounted && _pageController.hasClients) {
                                  _pageController.jumpToPage(currentPage);
                                }
                              });
                            }
                          }
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('音量键翻页'),
                subtitle: const Text('菜单隐藏时，音量上下键翻页'),
                value: volumeKeyPaging,
                onChanged: (v) async {
                  setSheetState(() => volumeKeyPaging = v);
                  if (!mounted) return;
                  setState(() => _volumeKeyPaging = v);
                  await _saveComicReaderPrefs();
                  await _syncNativeVolumeKeyPaging();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('屏幕常亮'),
                subtitle: const Text('阅读时保持屏幕常亮'),
                value: keepScreenOn,
                onChanged: (v) async {
                  setSheetState(() => keepScreenOn = v);
                  if (!mounted) return;
                  setState(() => _keepScreenOn = v);
                  _applyKeepScreenOn();
                  await _saveComicReaderPrefs();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _saveHistory({int? page}) {
    if (widget.mangaId <= 0) return;
    final p = (page ?? _currentPage).clamp(
      0,
      _images.isEmpty ? 0 : _images.length - 1,
    );
    if (!_initialPageApplied && _initialPage > 0 && p <= 0) return;
    // 不允许用 0 进度覆盖已有阅读记录（否则 resume 会从头开始）。
    for (final h in legacy_user.UserStore().watchHistory) {
      if (h.mid == AppConfig.comicMid &&
          h.videoId == widget.mangaId.toString() &&
          h.episodeIndex == _index) {
        if (h.positionSeconds > 0 && p <= 0) return;
        break;
      }
    }
    unawaited(
      legacy_user.UserStore().addWatchHistory(
        legacy_user.WatchHistoryItem(
          mid: AppConfig.comicMid,
          videoId: widget.mangaId.toString(),
          episodeIndex: _index,
          positionSeconds: p,
          durationSeconds: _images.length,
          playFrom: _sources.isEmpty ? '' : _sources[_sourceIndex].from,
          timestamp: DateTime.now(),
          videoTitle: widget.title,
          videoCover: _cover,
        ),
      ),
    );
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final chapter = _chapter;
    if (chapter == null) {
      setState(() {
        _loading = false;
        _images = const [];
      });
      return;
    }

    final cached = _chapterImagesCache[_index];
    if (cached != null && cached.isNotEmpty) {
      setState(() {
        _images = cached;
        _loading = false;
        _error = null;
      });
      if (!_initialPageApplied && _initialPage > 0) {
        _initialPageApplied = true;
        final target = _initialPage.clamp(
          0,
          cached.isEmpty ? 0 : cached.length - 1,
        );
        _verticalIndex = target;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_readerSettings.pageTurn == ReaderPageTurn.vertical) {
            if (_scrollController.hasClients && cached.isNotEmpty) {
              final max = _scrollController.position.maxScrollExtent;
              final denom = (cached.length - 1).clamp(1, 999999);
              final offset = (target / denom) * max;
              _scrollController.jumpTo(offset.clamp(0.0, max));
            }
          } else if (_pageController.hasClients) {
            _pageController.jumpToPage(target);
          }
        });
      }
      _pruneChapterCache();
      // ignore: discarded_futures
      _precacheAllImages(cached);
      _preloadChapterByIndex(_index + 1);
      _maybePreloadNextChapter(_verticalIndex);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final images = await _resolveChapterImages(chapter);
      if (images.isEmpty) {
        throw Exception('未解析到可显示的图片，请检查漫画源/解析接口配置');
      }
      if (!mounted) return;
      if (generation != _loadGeneration) return;
      _chapterImagesCache[_index] = images;
      _pruneChapterCache();
      setState(() {
        _images = images;
        _loading = false;
      });
      // ignore: discarded_futures
      _precacheAllImages(images);
      if (!_initialPageApplied && _initialPage > 0) {
        _initialPageApplied = true;
        final target = _initialPage.clamp(
          0,
          images.isEmpty ? 0 : images.length - 1,
        );
        _verticalIndex = target;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_readerSettings.pageTurn == ReaderPageTurn.vertical) {
            if (_scrollController.hasClients && images.isNotEmpty) {
              final max = _scrollController.position.maxScrollExtent;
              final denom = (images.length - 1).clamp(1, 999999);
              final offset = (target / denom) * max;
              _scrollController.jumpTo(offset.clamp(0.0, max));
            }
          } else if (_pageController.hasClients) {
            _pageController.jumpToPage(target);
          }
        });
      }
      _preloadChapterByIndex(_index + 1);
      _maybePreloadNextChapter(_verticalIndex);
    } catch (e) {
      if (!mounted) return;
      if (generation != _loadGeneration) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
      return;
    }
    final goToEnd = _pendingGoToEnd;
    _pendingGoToEnd = false;
    // 若已按历史进度恢复到指定页，不要再重置到第 0 页
    if (!goToEnd && _initialPageApplied) {
      _saveHistory(page: _verticalIndex);
      return;
    }
    _verticalIndex = goToEnd && _images.isNotEmpty ? _images.length - 1 : 0;
    if (generation == _loadGeneration) {
      if (_scrollController.hasClients) {
        if (goToEnd && _images.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scrollController.hasClients)
              _scrollController.jumpTo(
                _scrollController.position.maxScrollExtent,
              );
          });
        } else {
          _scrollController.jumpTo(0);
        }
      }
      if (_pageController.hasClients) {
        final target = goToEnd && _images.isNotEmpty ? _images.length - 1 : 0;
        _pageController.jumpToPage(target);
      }
    }
    _saveHistory(page: _verticalIndex);
  }

  String _decodeChapterUrl(String rawUrl) {
    final value = rawUrl.trim();
    final match = RegExp(r'^[A-Za-z0-9_-]+-base64\(([^()]*)\)$')
        .firstMatch(value);
    if (match != null) {
      try {
        var payload = match.group(1)!.replaceAll('-', '+').replaceAll('_', '/');
        payload += '=' * ((4 - payload.length % 4) % 4);
        return utf8.decode(base64.decode(payload));
      } catch (_) {}
    }
    // 纯 base64
    try {
      var payload = value.replaceAll('-', '+').replaceAll('_', '/');
      payload += '=' * ((4 - payload.length % 4) % 4);
      final decoded = utf8.decode(base64.decode(payload));
      if (decoded.startsWith('http://') || decoded.startsWith('https://'))
        return decoded;
    } catch (_) {}
    return value;
  }

  Future<String> _resolveChapterClientSide(String rawUrl) async {
    final chapterUrl = _decodeChapterUrl(rawUrl);
    if (!chapterUrl.startsWith('http://') &&
        !chapterUrl.startsWith('https://')) {
      return '';
    }
    final html = await _api.fetchText(chapterUrl);
    if (html.trim().isEmpty) return '';
    final images = <String>[];
    final seen = <String>{};
    void add(String src) {
      var s = src.trim().replaceAll('&amp;', '&');
      if (s.isEmpty || s.startsWith('data:')) return;
      if (s.startsWith('//')) s = 'https:$s';
      if (s.startsWith('/')) {
        final uri = Uri.tryParse(chapterUrl);
        if (uri != null) s = '${uri.scheme}://${uri.host}$s';
      }
      if (!s.startsWith('http://') && !s.startsWith('https://')) return;
      if (RegExp(
        r'(logo|icon|avatar|favicon|loading|placeholder|\.svg|/cover/|/recommend/|/banner/|default_cover)',
        caseSensitive: false,
      ).hasMatch(s))
        return;
      if (seen.add(s)) images.add(s);
    }

    final patterns = [
      RegExp(r'''<amp-img[^>]+src=["']([^"']+)["']''', caseSensitive: false),
      RegExp(r'''<img[^>]+data-src=["']([^"']+)["']''', caseSensitive: false),
      RegExp(
        r'''<img[^>]+data-original=["']([^"']+)["']''',
        caseSensitive: false,
      ),
      RegExp(r'''<img[^>]+src=["']([^"']+)["']''', caseSensitive: false),
    ];
    for (final re in patterns) {
      for (final m in re.allMatches(html)) {
        add(m.group(1) ?? '');
      }
      if (images.length >= 3) break;
    }
    // 如果过滤后太少，放宽但仍排除明显非内容
    final contentImages = images
        .where(
          (s) =>
              RegExp(
                r'(bzcdn|baozimh|twmanga|comic|chapter|manga|scomic)',
                caseSensitive: false,
              ).hasMatch(s) &&
              !RegExp(
                r'(/cover/|/recommend/|/banner/|default_cover)',
                caseSensitive: false,
              ).hasMatch(s),
        )
        .toList();
    final result = contentImages.length >= 2 ? contentImages : images;
    return result.join('\n');
  }

  bool _looksLikeImage(String url) {
    final lower = url.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  void _goChapter(int delta, {bool goToEnd = false}) {
    final next = _index + delta;
    if (next < 0 || next >= _chapters.length) {
      showGlassMessage(context, delta < 0 ? '已经是第一话' : '已经是最后一话');
      return;
    }
    final prev = _index;
    setState(() {
      _index = next;
      _pendingGoToEnd = goToEnd;
      _dragPage = null;
    });
    _load();
    if (delta > 0 && next > prev) {
      _adScheduler.onChapterCompleted(chapterIndex: prev);
      unawaited(_adScheduler.tryShowAtPausePoint(reason: 'comic_chapter_end'));
    }
  }

  Future<void> _openCatalog() async {
    final selected = await showGlassSheet<int>(
      context,
      builder: (context) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.82,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '目录 · ${_chapters.length} 话',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: GlassPalette.ink,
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
                      color: i == _index
                          ? GlassPalette.accent
                          : GlassPalette.inkSoft,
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
    if (selected != null) {
      setState(() {
        _index = selected;
        _verticalIndex = 0;
        _dragPage = null;
      });
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      _load();
    }
  }

  Future<void> _openSourcePicker() async {
    final selected = await showGlassSheet<int>(
      context,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
              '切换来源',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: GlassPalette.ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (var i = 0; i < _sources.length; i++)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: Text(
                _sources[i].label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: i == _sourceIndex
                      ? GlassPalette.accent
                      : GlassPalette.ink,
                  fontWeight: i == _sourceIndex
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
              subtitle: Text(
                '${_sources[i].chapters.length}话',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: GlassPalette.inkSoft,
                  fontSize: 12,
                ),
              ),
              onTap: () => Navigator.of(context).pop(i),
            ),
        ],
      ),
    );
    if (selected == null || selected == _sourceIndex) return;
    setState(() {
      _sourceIndex = selected;
      _index = _index.clamp(0, _chapters.length - 1);
      _verticalIndex = 0;
      _dragPage = null;
      _controlsVisible = true;
    });
    _syncNativeVolumeKeyPaging();
    if (_pageController.hasClients) _pageController.jumpToPage(0);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final hasPrev = _index > 0;
    final hasNext = _index < _chapters.length - 1;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: _buildReader()),
          if (_controlsVisible)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: .72),
                      Colors.black.withValues(alpha: .0),
                    ],
                  ),
                ),
                padding: EdgeInsets.fromLTRB(
                  8,
                  MediaQuery.viewPaddingOf(context).top + 8,
                  8,
                  10,
                ),
                child: Row(
                  children: [
                    GlassIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      size: 40,
                      iconSize: 18,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _chapter?.name ?? widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_controlsVisible)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .2),
                      blurRadius: 18,
                    ),
                  ],
                ),
                padding: EdgeInsets.fromLTRB(
                  14,
                  10,
                  14,
                  8 + MediaQuery.viewPaddingOf(context).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        TextButton(
                          onPressed: hasPrev ? () => _goChapter(-1) : null,
                          child: const Text('上一话'),
                        ),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Slider(
                                value: _images.isEmpty
                                    ? 0
                                    : (_dragPage ??
                                              (_currentPage + 1)
                                                  .clamp(1, _images.length)
                                                  .toDouble())
                                          .clamp(
                                            _images.isEmpty ? 0.0 : 1.0,
                                            _images.isEmpty
                                                ? 1.0
                                                : _images.length.toDouble(),
                                          ),
                                min: _images.isEmpty ? 0 : 1,
                                max: _images.isEmpty
                                    ? 1
                                    : _images.length.toDouble(),
                                divisions: _images.isEmpty
                                    ? null
                                    : (_images.length > 1
                                          ? _images.length - 1
                                          : 1),
                                label: _images.isEmpty
                                    ? null
                                    : '${(_dragPage ?? (_currentPage + 1).toDouble()).round().clamp(1, _images.length)}',
                                onChanged: _images.isEmpty
                                    ? null
                                    : (value) {
                                        // 拖动时只更新 UI，松手再跳转（避免卡顿）
                                        setState(() => _dragPage = value);
                                      },
                                onChangeEnd: _images.isEmpty
                                    ? null
                                    : (value) {
                                        final target =
                                            value.round().clamp(
                                              1,
                                              _images.length,
                                            ) -
                                            1;
                                        setState(() => _dragPage = null);
                                        if (_readerSettings.pageTurn ==
                                            ReaderPageTurn.vertical) {
                                          if (_scrollController.hasClients) {
                                            final pos =
                                                _scrollController.position;
                                            final maxExt = pos.maxScrollExtent;
                                            final ratio = _images.length <= 1
                                                ? 0.0
                                                : target / (_images.length - 1);
                                            _scrollController.jumpTo(
                                              ratio * maxExt,
                                            );
                                          }
                                          setState(
                                            () => _verticalIndex = target,
                                          );
                                        } else if (_pageController.hasClients) {
                                          _pageController.jumpToPage(target);
                                        }
                                        _saveHistory(page: target);
                                      },
                              ),
                              Text(
                                _images.isEmpty
                                    ? '0 / 0 (0%)'
                                    : () {
                                        final p =
                                            (_dragPage ??
                                                    (_currentPage + 1)
                                                        .clamp(
                                                          1,
                                                          _images.length,
                                                        )
                                                        .toDouble())
                                                .round()
                                                .clamp(1, _images.length);
                                        final pct = (p / _images.length * 100)
                                            .clamp(0, 100)
                                            .round();
                                        return '$p / ${_images.length} ($pct%)';
                                      }(),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: hasNext ? () => _goChapter(1) : null,
                          child: const Text('下一话'),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _readerAction(Icons.list, '目录', _openCatalog),
                        _readerAction(
                          Icons.alt_route_rounded,
                          '换源',
                          _openSourcePicker,
                        ),
                        _readerAction(
                          Icons.settings_outlined,
                          '设置',
                          _openReaderSettings,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (!_controlsVisible)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => _setControlsVisible(true),
              ),
            ),
        ],
      ),
    );
  }

  void _onVerticalScroll() {
    // 恢复页码进行中，滚动几何不应抢占当前页
    if (!_initialPageApplied && _initialPage > 0) return;
    if (!_scrollController.hasClients || _images.isEmpty) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= 0) return;
    final ratio = (pos.pixels / pos.maxScrollExtent).clamp(0.0, 1.0);
    final idx = (ratio * (_images.length - 1)).round().clamp(
      0,
      _images.length - 1,
    );
    if (idx != _verticalIndex && mounted) {
      setState(() => _verticalIndex = idx);
      _saveHistory(page: idx);
    }
  }

  int get _currentPage {
    if (_readerSettings.pageTurn == ReaderPageTurn.vertical)
      return _verticalIndex;
    return _pageController.hasClients ? (_pageController.page ?? 0).round() : 0;
  }

  Widget _readerAction(IconData icon, String label, VoidCallback? onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.black87, size: 24),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(color: Colors.black87, fontSize: 12),
              ),
            ],
          ),
        ),
      );

  Widget _buildReader() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white70),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '加载失败：$_error',
                style: const TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('重试')),
            ],
          ),
        ),
      );
    }
    if (_images.isEmpty) {
      return const Center(
        child: Text('本章暂无图片', style: TextStyle(color: Colors.white70)),
      );
    }
    if (_readerSettings.pageTurn == ReaderPageTurn.vertical) {
      return GestureDetector(
        onTap: () => _setControlsVisible(!_controlsVisible),
        child: NotificationListener<OverscrollNotification>(
          onNotification: (n) {
            if (_chapterSwitching) return false;
            if (n.overscroll < 0 &&
                _index > 0 &&
                _scrollController.hasClients &&
                _scrollController.position.pixels <= 0) {
              _chapterSwitching = true;
              _goChapter(-1, goToEnd: true);
              Future.delayed(const Duration(milliseconds: 400), () {
                _chapterSwitching = false;
              });
              return true;
            }
            if (n.overscroll > 0 &&
                _index < _chapters.length - 1 &&
                _scrollController.hasClients &&
                _scrollController.position.pixels >=
                    _scrollController.position.maxScrollExtent - 2) {
              _chapterSwitching = true;
              _goChapter(1);
              Future.delayed(const Duration(milliseconds: 400), () {
                _chapterSwitching = false;
              });
              return true;
            }
            return false;
          },
          child: ListView.builder(
            controller: _scrollController,
            padding: EdgeInsets.zero,
            itemCount: _images.length,
            itemBuilder: (context, index) =>
                _comicImage(_images[index], fit: BoxFit.fitWidth),
          ),
        ),
      );
    }
    return NotificationListener<OverscrollNotification>(
      onNotification: (n) {
        if (_chapterSwitching) return false;
        // 起始页继续右拉/上拉：上一章（末页）
        if (n.overscroll < 0 && _currentPage <= 0 && _index > 0) {
          _chapterSwitching = true;
          _goChapter(-1, goToEnd: true);
          Future.delayed(const Duration(milliseconds: 400), () {
            _chapterSwitching = false;
          });
          return true;
        }
        // 末页继续左拉/下拉：下一章
        if (n.overscroll > 0 &&
            _currentPage >= _images.length - 1 &&
            _index < _chapters.length - 1) {
          _chapterSwitching = true;
          _goChapter(1);
          Future.delayed(const Duration(milliseconds: 400), () {
            _chapterSwitching = false;
          });
          return true;
        }
        return false;
      },
      child: PageView.builder(
        controller: _pageController,
        reverse: false,
        pageSnapping: true,
        physics: const BouncingScrollPhysics(),
        itemCount: _images.length,
        onPageChanged: (i) {
          _verticalIndex = i;
          _saveHistory(page: i);
          _maybePreloadNextChapter(i);
        },
        itemBuilder: (context, index) {
          final pageWidget = RepaintBoundary(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _setControlsVisible(!_controlsVisible),
              child: _comicImage(_images[index]),
            ),
          );

          Widget wrap(Widget child) {
            if (_readerSettings.pageTurn == ReaderPageTurn.cover) {
              return AnimatedBuilder(
                animation: _pageController,
                builder: (context, c) {
                  double pagePos = _currentPage.toDouble();
                  if (_pageController.hasClients &&
                      _pageController.position.haveDimensions) {
                    pagePos = _pageController.page ?? pagePos;
                  }
                  final delta = pagePos - index;
                  // 下一页保持静止在底下，当前页随 PageView 滑走露出下一页（揭开效果）
                  if (delta < 0 && delta >= -1) {
                    return Transform.translate(
                      offset: Offset(
                        -delta * MediaQuery.of(context).size.width,
                        0,
                      ),
                      child: c,
                    );
                  }
                  // 上一页回翻时保持在上层可见
                  if (delta > 0 && delta <= 1) {
                    return Transform.translate(
                      offset: Offset(
                        delta * MediaQuery.of(context).size.width,
                        0,
                      ),
                      child: IgnorePointer(child: c),
                    );
                  }
                  return c!;
                },
                child: child,
              );
            }
            // 仿真翻页已移除（当前使用覆盖/平移/上下模式）
            return child;
          }

          return wrap(pageWidget);
        },
      ),
    );
  }

  Widget _comicImage(String url, {BoxFit fit = BoxFit.contain}) =>
      CachedNetworkImage(
        imageUrl: url,
        fit: fit,
        width: double.infinity,
        memCacheWidth: 1080,
        placeholder: (_, _) => const AspectRatio(
          aspectRatio: 3 / 4,
          child: Center(
            child: CircularProgressIndicator(color: Colors.white54),
          ),
        ),
        errorWidget: (_, _, _) => const AspectRatio(
          aspectRatio: 3 / 4,
          child: Center(
            child: Icon(Icons.broken_image_outlined, color: Colors.white38),
          ),
        ),
      );
}

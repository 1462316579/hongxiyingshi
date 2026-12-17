import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../reference/page/models/vlc_video_controller.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

/// 直播模块:搜索 + 分类 Tab + 频道列表 + 多线路播放器。
class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  final _api = MobileApi.instance;
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _channels = const [];
  int _categoryId = 0;
  String _keyword = '';
  bool _loadingCategories = true;
  bool _loadingChannels = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _loadingCategories = true;
      _error = null;
    });
    try {
      final list = await _api.fetchLiveCategories();
      if (!mounted) return;
      setState(() => _categories = list);
      _selectCategory(0);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingCategories = false;
        _loadingChannels = false;
      });
    }
  }

  void _selectCategory(int id) {
    setState(() {
      _categoryId = id;
      _loadingChannels = true;
    });
    _loadChannels();
  }

  void _submitSearch(String value) {
    setState(() {
      _keyword = value.trim();
      _loadingChannels = true;
    });
    _loadChannels();
  }

  Future<void> _loadChannels() async {
    try {
      final result = await _api.fetchLiveList(
        categoryId: _categoryId,
        keyword: _keyword,
        limit: 100,
      );
      if (!mounted) return;
      setState(() {
        _channels = result.items;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _loadingCategories = false;
          _loadingChannels = false;
        });
      }
    }
  }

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
                Text(
                  '直播',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
            child: GlassTextField(
              controller: _searchController,
              hintText: '搜索直播频道',
              icon: Icons.search_rounded,
              textInputAction: TextInputAction.search,
              onSubmitted: _submitSearch,
              suffix: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchController.clear();
                        _submitSearch('');
                      },
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: GlassPalette.inkFaint,
                      ),
                    ),
            ),
          ),
          if (_categories.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length + 1,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final id = index == 0
                      ? 0
                      : asInt(
                          _categories[index - 1]['cate_id'] ??
                              _categories[index - 1]['id'],
                        );
                  final name = index == 0
                      ? '全部'
                      : asString(
                          _categories[index - 1]['cate_name'] ??
                              _categories[index - 1]['name'],
                        );
                  final selected = id == _categoryId;
                  return GlassPill(
                    label: name,
                    selected: selected,
                    onTap: () => _selectCategory(id),
                  );
                },
              ),
            ),
          const SizedBox(height: 12),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loadingCategories || _loadingChannels) {
      return const GlassLoading();
    }
    if (_error != null && _channels.isEmpty) {
      return GlassErrorView(message: _error!, onRetry: _loadCategories);
    }
    if (_channels.isEmpty) {
      return GlassEmpty(
        message: _keyword.isEmpty ? '该分类暂无直播频道' : '没有找到相关直播',
        icon: Icons.live_tv_outlined,
      );
    }
    return RefreshIndicator(
      onRefresh: _loadChannels,
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 100),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.3,
        ),
        itemCount: _channels.length,
        itemBuilder: (context, index) =>
            _ChannelCard(channel: _channels[index]),
      ),
    );
  }
}

class _ChannelCard extends StatelessWidget {
  const _ChannelCard({required this.channel});

  final Map<String, dynamic> channel;

  @override
  Widget build(BuildContext context) {
    final name = asString(
      channel['live_name'] ?? channel['name'] ?? channel['title'],
    );
    final pic = asString(
      channel['live_pic'] ?? channel['pic'] ?? channel['cover'],
    );
    final viewers = asInt(
      channel['live_hits'] ?? channel['viewers'] ?? channel['online'],
    );
    final lines = _lines(channel);
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 14,
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: lines.isEmpty
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LivePlayerPage(title: name, lines: lines),
                ),
              ),
        borderRadius: BorderRadius.circular(GlassPalette.radiusMd),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (pic.isNotEmpty)
              CachedNetworkImage(
                imageUrl: MobileApi.instance.imageUrl(pic),
                fit: BoxFit.cover,
                errorWidget: (_, _, _) =>
                    const ColoredBox(color: GlassPalette.glassFillStrong),
              )
            else
              const ColoredBox(color: GlassPalette.glassFillStrong),
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black87],
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.redAccent,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'LIVE',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (viewers > 0)
                        Text(
                          viewers >= 10000
                              ? '${(viewers / 10000).toStringAsFixed(1)}w'
                              : '$viewers',
                          style: TextStyle(fontSize: 10, color: Colors.white70),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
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
}

/// 从频道数据中解析多线路列表。
List<LiveLine> _lines(Map<String, dynamic> channel) {
  final raw = channel['live_url_list'];
  if (raw is List) {
    final result = <LiveLine>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final url = asString(item['url']);
      if (url.isEmpty) continue;
      result.add(
        LiveLine(
          name: asString(item['name'], '线路${result.length + 1}'),
          url: url,
        ),
      );
    }
    if (result.isNotEmpty) return result;
  }
  final single = asString(channel['live_url'] ?? channel['url']);
  if (single.isEmpty) return const [];
  final result = <LiveLine>[];
  for (final part in single.split('#')) {
    final value = part.trim();
    if (value.isEmpty) continue;
    var name = '线路${result.length + 1}';
    var url = value;
    final idx = value.indexOf(r'$');
    if (idx > 0) {
      name = value.substring(0, idx).trim();
      url = value.substring(idx + 1).trim();
    }
    if (url.isNotEmpty) result.add(LiveLine(name: name, url: url));
  }
  return result;
}

class LiveLine {
  const LiveLine({required this.name, required this.url});

  final String name;
  final String url;
}

/// 直播播放器(基于 video_player,横屏沉浸,支持多线路切换)。
class LivePlayerPage extends StatefulWidget {
  const LivePlayerPage({super.key, required this.title, required this.lines});

  final String title;
  final List<LiveLine> lines;

  @override
  State<LivePlayerPage> createState() => _LivePlayerPageState();
}

class _LivePlayerPageState extends State<LivePlayerPage> {
  VlcVideoController? _controller;
  String? _error;
  bool _initializing = true;
  int _lineIndex = 0;

  LiveLine get _line =>
      widget.lines[_lineIndex.clamp(0, widget.lines.length - 1).toInt()];

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _init();
  }

  Future<void> _init() async {
    final old = _controller;
    _controller = null;
    await old?.disposeSafely();
    if (!mounted) return;
    setState(() {
      _initializing = true;
      _error = null;
    });
    try {
      if (widget.lines.isEmpty) throw Exception('没有可用直播线路');
      final uri = Uri.tryParse(_line.url.trim());
      if (uri == null ||
          !(uri.scheme == 'http' || uri.scheme == 'https') ||
          uri.host.isEmpty) {
        throw Exception('无效的直播地址');
      }
      final c = VlcVideoController();
      try {
        await c.initialize(url: _line.url.trim(), play: true);
      } catch (_) {
        await c.disposeSafely();
        rethrow;
      }
      if (!mounted) {
        await c.disposeSafely();
        return;
      }
      _controller = c;
      setState(() {
        _initializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error = e.toString();
      });
    }
  }

  void _switchLine(int index) {
    if (index == _lineIndex) return;
    setState(() => _lineIndex = index);
    _init();
  }

  @override
  void dispose() {
    _controller?.disposeSafely();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (c != null && c.value.isInitialized)
            Center(
              child: AspectRatio(
                aspectRatio: c.value.aspectRatio,
                child: c.buildView(),
              ),
            ),
          if (_initializing) const Center(child: CircularProgressIndicator()),
          if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '直播流加载失败: $_error',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _init,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('重试'),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            top: 20,
            left: 16,
            right: 16,
            child: Row(
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  size: 40,
                  iconSize: 18,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Spacer(),
                if (widget.lines.length > 1) ...[
                  PopupMenuButton<int>(
                    tooltip: '切换线路',
                    initialValue: _lineIndex,
                    onSelected: _switchLine,
                    itemBuilder: (context) => [
                      for (var i = 0; i < widget.lines.length; i++)
                        PopupMenuItem<int>(
                          value: i,
                          child: Text(widget.lines[i].name),
                        ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.alt_route_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _line.name,
                            style: TextStyle(fontSize: 12, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (c != null)
                  GlassIconButton(
                    icon: c.value.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 40,
                    onTap: () {
                      setState(() {
                        if (c.value.isPlaying) {
                          c.pause();
                        } else {
                          c.play();
                        }
                      });
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

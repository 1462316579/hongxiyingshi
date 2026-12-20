import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/models/video.dart';
import '../core/session.dart';
import '../theme/glass_theme.dart';
import '../utils/sniff_webview.dart';
import '../widgets/liquid_glass.dart';
import '../reference/page/watch_room_page.dart';
import 'search_page.dart';

class WatchCreateRoomPage extends StatefulWidget {
  const WatchCreateRoomPage({
    super.key,
    this.initialVodId,
    this.initialVodName = '',
  });

  final int? initialVodId;
  final String initialVodName;

  @override
  State<WatchCreateRoomPage> createState() => _WatchCreateRoomPageState();
}

class _WatchCreateRoomPageState extends State<WatchCreateRoomPage> {
  final _api = MobileApi.instance;
  final _titleCtrl = TextEditingController();
  final _pwdCtrl = TextEditingController();

  int? _selectedVodId;
  String _selectedVodName = '';
  bool _busy = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _titleCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    if ((widget.initialVodId ?? 0) > 0 && widget.initialVodName.isNotEmpty) {
      _selectedVodId = widget.initialVodId;
      _selectedVodName = widget.initialVodName;
      _titleCtrl.text = '${Session.instance.user?.displayName ?? '我'}的一起看';
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _pwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    final picked = await Navigator.of(context).push<VideoItem>(
      MaterialPageRoute(
        builder: (_) => const SearchPage(standalone: true, pickMode: true),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedVodId = picked.id;
      _selectedVodName = picked.name;
      _titleCtrl.text = picked.name;
    });
  }

  Future<
    ({
      String url,
      Map<String, String> headers,
      int sourceIndex,
      int episodeIndex,
    })
  >
  _resolveFirstPlayable(int vodId) async {
    final detail = await _api.fetchDetail(vodId);
    if (detail.playSources.isEmpty) {
      throw Exception('该影片暂无可播放线路');
    }
    final source = detail.playSources.first;
    if (source.episodes.isEmpty) {
      throw Exception('该线路暂无剧集');
    }
    final raw = source.episodes.first.url.trim().replaceAll(r'\/', '/');
    final headers = <String, String>{
      'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
    };
    if (source.referer.isNotEmpty) headers['Referer'] = source.referer;

    String? playUrl;
    final cached = await _api.getWatchResolvedPlayCache(
      vodId: vodId,
      sourceIndex: 0,
      episodeIndex: 0,
      rawUrl: raw,
    );
    headers.addAll(cached.headers);
    if (cached.isValid) playUrl = cached.url;
    if (!isValidPlayUrl(playUrl)) {
      final lower = raw.toLowerCase();
      final needsParse =
          source.needsParse ||
          lower.contains('player-code-') ||
          lower.startsWith('section:') ||
          lower.startsWith('cycani_section:');
      final from = source.code.isNotEmpty ? source.code : source.show;
      final detailed = await _api.resolvePlayDetailed(
        raw,
        customParseUrl: source.needsParse ? source.parseUrl : null,
        needsParse: needsParse,
        from: from,
        module: 'vod',
        mid: 1,
      );
      headers.addAll(detailed.headers);
      if (isValidPlayUrl(detailed.url) && !detailed.sniff) {
        playUrl = detailed.url;
      } else {
        playUrl = await _api.resolvePlayUrl(
          raw,
          customParseUrl: source.needsParse ? source.parseUrl : null,
          needsParse: needsParse,
          from: from,
          module: 'vod',
        );
      }
      if (isValidPlayUrl(playUrl)) {
        _api.setWatchResolvedPlayCache(
          vodId: vodId,
          sourceIndex: 0,
          episodeIndex: 0,
          rawUrl: raw,
          url: playUrl!.trim(),
          headers: headers,
        );
      }
    }
    return (
      url: (isValidPlayUrl(playUrl) ? playUrl!.trim() : ''),
      headers: headers,
      sourceIndex: 0,
      episodeIndex: 0,
    );
  }

  Future<void> _create() async {
    final user = Session.instance.user;
    if (user == null) {
      showGlassMessage(context, '请先登录');
      return;
    }
    final vodId = _selectedVodId;
    if (vodId == null || vodId <= 0) {
      showGlassMessage(context, '请先选择视频');
      return;
    }
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      showGlassMessage(context, '请输入房间标题');
      return;
    }
    final pwd = _pwdCtrl.text;
    if (pwd.isNotEmpty && (pwd.length < 6 || pwd.length > 20)) {
      showGlassMessage(context, '房间密码需为6-20位');
      return;
    }

    setState(() => _busy = true);
    try {
      // 与详情页一致：先云端解析出可播地址，再创建房间（不做本地嗅探）。
      final resolved = await _resolveFirstPlayable(vodId);
      final res = await _api.createWatchRoom(
        roomName: title,
        vodId: vodId,
        vodName: _selectedVodName,
        userName: user.displayName,
        password: pwd.isEmpty ? null : pwd,
        playUrl: resolved.url.isNotEmpty ? resolved.url : null,
        playHeaders: resolved.headers.isNotEmpty ? resolved.headers : null,
        sourceIndex: resolved.sourceIndex,
        episodeIndex: resolved.episodeIndex,
      );
      if (!mounted) return;
      final room = asMap(res['room']);
      final roomId = asInt(room['room_id'], asInt(res['room_id']));
      if (roomId <= 0) throw Exception('创建失败');
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => WatchRoomPage(
            roomId: roomId,
            roomName: asString(room['room_name'], title),
            wsUrl: asString(res['ws_url']),
            tcpHost: asString(res['tcp_host']),
            tcpPort: asInt(res['tcp_port']),
            password: pwd,
            vodId: asInt(room['vod_id'], vodId),
            vodName: asString(room['vod_name'], _selectedVodName),
            playUrl: resolved.url.isNotEmpty ? resolved.url : null,
            playHeaders: resolved.headers.isNotEmpty ? resolved.headers : null,
            initialSourceIndex: resolved.sourceIndex,
            initialEpisodeIndex: resolved.episodeIndex,
          ),
        ),
      );
    } catch (e) {
      if (mounted) showGlassMessage(context, '创建失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(
                    child: Text(
                      '创建房间',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 40),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.asset(
                              'assets/image/id.jpg',
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => _defaultCover(),
                            ),
                            Container(
                              color: Colors.black.withValues(alpha: 0.18),
                            ),
                            Positioned(
                              left: 14,
                              top: 14,
                              child: Text(
                                '房间名: ${_titleCtrl.text.trim().isEmpty ? "未命名" : _titleCtrl.text.trim()}',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (_selectedVodName.isNotEmpty)
                              Positioned(
                                left: 14,
                                bottom: 14,
                                right: 14,
                                child: Text(
                                  _selectedVodName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      '房间标题',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: GlassTextField(
                            controller: _titleCtrl,
                            hintText: '请输入房间标题',
                            icon: Icons.edit_outlined,
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: _pickVideo,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                            child: Text(
                              '选择视频',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      '房间密码',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xCC1A1F34)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.white.withValues(alpha: 0.14)
                              : const Color(0xFFE7E9EE),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: 0.45),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _pwdCtrl,
                              obscureText: _obscure,
                              maxLength: 20,
                              onChanged: (_) => setState(() {}),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                hintText: '请输入房间密码(6-20位)（选填）',
                                hintStyle: TextStyle(
                                  color: Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.45),
                                ),
                                counterText: '',
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _obscure = !_obscure),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                _obscure
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                size: 20,
                                color: Theme.of(context).colorScheme.onSurface
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${_pwdCtrl.text.length}/20',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF8B1E1E),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _busy ? null : _create,
                        child: Text(
                          _busy ? '创建中...' : '立即创建',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _defaultCover() {
    return Image.asset(
      'assets/image/watch_create_default.png',
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF5A1A1A), Color(0xFF2D1010)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: const Center(
          child: Icon(Icons.theaters_rounded, color: Colors.white54, size: 56),
        ),
      ),
    );
  }
}

class _WatchVideoSearchPage extends StatefulWidget {
  const _WatchVideoSearchPage({required this.api});
  final MobileApi api;

  @override
  State<_WatchVideoSearchPage> createState() => _WatchVideoSearchPageState();
}

class _WatchVideoSearchPageState extends State<_WatchVideoSearchPage> {
  final TextEditingController _ctrl = TextEditingController();
  List<VideoItem> _items = const [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final kw = _ctrl.text.trim();
    if (kw.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.search(kw, page: 1, limit: 30);
      if (!mounted) return;
      setState(() {
        _items = res.items.toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(
                    child: Text(
                      '搜索视频',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 40),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: GlassTextField(
                      controller: _ctrl,
                      hintText: '搜索视频名称',
                      icon: Icons.search_rounded,
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(onPressed: _search, child: Text('搜索')),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Text(
                        _error!,
                        style: TextStyle(color: GlassPalette.inkSoft),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: _items.length,
                      itemBuilder: (_, i) {
                        final v = _items[i];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 4,
                          ),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: v.pic.isNotEmpty
                                ? Image.network(
                                    v.pic,
                                    width: 52,
                                    height: 72,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      width: 52,
                                      height: 72,
                                      color: const Color(0xFFEDEFF3),
                                    ),
                                  )
                                : Container(
                                    width: 52,
                                    height: 72,
                                    color: const Color(0xFFEDEFF3),
                                    child: const Icon(
                                      Icons.movie_rounded,
                                      color: Colors.grey,
                                    ),
                                  ),
                          ),
                          title: Text(
                            v.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            v.remarks.isNotEmpty ? v.remarks : '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => Navigator.of(context).pop(v),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

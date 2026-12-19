import 'package:idsfun/mobile/core/app_log.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../core/session.dart';
import '../core/api/mobile_api.dart';
import '../reference/utils/navigation_guard.dart';
import '../reference/models/user_model.dart';
import 'login_page.dart';
import 'history_page.dart';
import 'profile_settings_page.dart';
import 'user_page.dart';
import 'favorites_page.dart';
import 'likes_page.dart';
import '../reference/page/download_page.dart';
import 'messages_page.dart';
import 'task_center_page.dart';
import 'member_page.dart';
import 'scan_tv_login_page.dart';
import '../reference/utils/history_navigation.dart';
import '../reference/utils/platform_support.dart';
import '../theme/glass_theme.dart';
import '../widgets/default_avatar_image.dart';
import '../widgets/liquid_glass.dart';
import '../reference/models/ads_model.dart';
import '../reference/ads/ads_config.dart';
import '../reference/page/models/color_models.dart';
import '../reference/utils/app_icons.dart';
import '../reference/utils/custom_icons.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  List<Map<String, String>> _customMenus = const [];
  User? get _user => UserStore().user;
  List<WatchHistoryItem> get _history => UserStore().watchHistory;
  bool _isLoading = false;
  late final AdsManager _ads = AdsManager.instance;
  int _historyRequestGeneration = 0;
  String _bgImage = '';

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _loadCustomMenus();
    _loadBgConfig();
    UserStore().revision.addListener(_onUserChanged);
    Session.instance.addListener(_onUserChanged);
    _ads.revision.addListener(_onUserChanged);
  }

  Future<void> _loadCustomMenus() async {
    try {
      final list = await MobileApi.instance.fetchCustomMenus();
      if (!mounted) return;
      setState(() => _customMenus = list);
    } catch (_) {}
  }

  Future<void> _loadBgConfig() async {
    try {
      final data = await MobileApi.instance.fetchAdvertConfig(platform: 'mobile');
      final cfg = data['config'];
      final map = cfg is Map ? Map<String, dynamic>.from(cfg) : <String, dynamic>{};
      final bg = (map['bg_image'] ?? data['bg_image'] ?? '').toString().trim();
      if (!mounted) return;
      setState(() => _bgImage = bg);
    } catch (_) {}
  }

  void _onUserChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    UserStore().revision.removeListener(_onUserChanged);
    Session.instance.removeListener(_onUserChanged);
    _ads.revision.removeListener(_onUserChanged);
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final generation = ++_historyRequestGeneration;
    // 未登录时直接展示登录入口，不阻塞页面
    if (!Session.instance.isLoggedIn) {
      if (mounted) setState(() => _isLoading = false);
      try {
        await UserStore().loadWatchHistory();
      } catch (_) {}
      return;
    }
    try {
      await UserStore().loadWatchHistory();
      await Session.instance.refreshProfile();
      await _mergeCloudHistory(generation);
    } catch (e) {
      appLog('加载用户数据失败: $e');
    } finally {
      if (mounted && generation == _historyRequestGeneration) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _mergeCloudHistory(int generation) async {
    final moduleIds = <int>{1, 2, 12, 13};
    final groups = await Future.wait(
      moduleIds.map(
        (mid) => MobileApi.instance.fetchHistoryForModule(mid: mid),
      ),
    );
    if (!mounted || generation != _historyRequestGeneration) return;
    final merged = List<WatchHistoryItem>.from(UserStore().watchHistory);
    var groupIndex = 0;
    for (final group in groups) {
      final requestedMid = moduleIds.elementAt(groupIndex++);
      for (final item in group.items) {
        final itemMid = item.mid > 0 ? item.mid : requestedMid;
        final cloud = WatchHistoryItem(
          historyId: item.id.toString(),
          mid: itemMid,
          videoId: item.vodId.toString(),
          episodeIndex: item.episodeIndex,
          positionSeconds: item.progress,
          durationSeconds: item.duration,
          playFrom: item.playSource,
          timestamp: item.time > 0
              ? DateTime.fromMillisecondsSinceEpoch(item.time * 1000)
              : DateTime.now(),
          videoTitle: item.name,
          videoCover: MobileApi.instance.imageUrl(item.pic),
        );
        final match = merged.indexWhere(
          (local) =>
              local.videoId == cloud.videoId &&
              local.episodeIndex == cloud.episodeIndex &&
              local.mid == cloud.mid,
        );
        if (match >= 0) {
          merged[match] = cloud;
        } else {
          merged.add(cloud);
        }
      }
    }
    merged.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    if (!mounted || generation != _historyRequestGeneration) return;
    await UserStore().saveWatchHistoryList(merged);
  }

  void _navigateToLogin() async {
    final result = await context.pushSafe(
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
    if (result == true && mounted) {
      _loadUserData();
    }
  }

  Future<void> _navigateToHistory() async {
    // 未登录时展示本地观看历史，登录后会自动合并云端记录。
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const HistoryPage()));
    if (mounted) setState(() {});
  }

  /// 需要登录的页面统一入口。
  void _requireLogin(VoidCallback onAuthenticated) {
    if (_user == null) {
      _navigateToLogin();
      return;
    }
    onAuthenticated();
  }

  void _goSettings() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const ProfileSettingsPage()));
  }

  /// 扫一扫。
  void _goScan() => _requireLogin(() async {
    final result = await context.pushSafe(
      MaterialPageRoute(builder: (_) => const ScanTvLoginPage()),
    );
    if (result == true && mounted) _loadUserData();
  });

  void _goProfileEdit() => _requireLogin(() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const UserPage()))
        .then((_) {
          if (mounted) _loadUserData();
        });
  });

  void _goFavorites() => _requireLogin(() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const FavoritesPage()));
  });

  void _goDownloads() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const DownloadPage()));
  }

  void _goMessageCenter() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const MessagesPage()));
  }

  void _showComingSoon(String label) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(label),
        content: const Text('该功能暂未开放，敬请期待'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  void _goTaskCenter() => _requireLogin(() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const TaskCenterPage()));
  });

  void _goRecharge() => _requireLogin(() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const MemberPage()));
  });

  Future<void> _showSponsorDialog() async {
    final ads = AdsManager.instance;
    if (!AdsConfig.loaded) {
      await ads.init();
    }
    if (!ads.hasRewardAd) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('赞助'),
          content: const Text('当前暂未配置激励广告，感谢您的支持。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    try {
      await ads.loadRewardAd();
      final user = Session.instance.user;
      final extra = <String, String>{};
      if (user != null) {
        extra['user_id'] = user.id.toString();
        extra['uid'] = user.id.toString();
      }
      await ads.showRewardAd(extra: extra.isEmpty ? null : extra);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('广告加载失败: $e')));
    }
  }

  Widget _buildAppBar({Color? iconColor}) {
    final color = iconColor ?? (Theme.of(context).iconTheme.color ?? Colors.black87);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            const Expanded(child: SizedBox()),
            IconButton(
              icon: Icon(AppIcons.notifications, color: color),
              tooltip: '消息中心',
              onPressed: _goMessageCenter,
            ),
            IconButton(
              icon: CustomIcons.icon(
                'ui_mine_1',
                AppIcons.scan,
                color: color,
              ),
              tooltip: '扫一扫',
              onPressed: _goScan,
            ),
            IconButton(
              icon: Icon(
                Theme.of(context).brightness == Brightness.dark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                color: color,
              ),
              tooltip: '切换日间/夜间模式',
              onPressed: () {
                final isDark = Theme.of(context).brightness == Brightness.dark;
                MobileThemeMode.instance.set(
                  isDark ? ThemeMode.light : ThemeMode.dark,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileHeader() {
    final bgUrl = MobileApi.instance.imageUrl(_bgImage);
    final hasBg = bgUrl.isNotEmpty;
    final onBg = hasBg ? Colors.white : (Theme.of(context).textTheme.titleLarge?.color ?? Colors.black87);
    final onBgSub = hasBg ? Colors.white.withValues(alpha: 0.85) : Colors.grey;

    final header = Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: hasBg
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF2B3245), Color(0xFF4A556F)],
              ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          if (hasBg)
            Positioned.fill(
              child: Image.network(
                bgUrl,
                fit: BoxFit.cover,
                alignment: Alignment.center,
                errorBuilder: (context, error, stackTrace) => Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF2B3245), Color(0xFF4A556F)],
                    ),
                  ),
                ),
              ),
            ),
          // 暗化渐变遮罩，保证白字/状态栏可读
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: hasBg ? 0.28 : 0.10),
                    Colors.black.withValues(alpha: hasBg ? 0.10 : 0.05),
                    Colors.black.withValues(alpha: hasBg ? 0.45 : 0.20),
                  ],
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildAppBar(iconColor: hasBg ? Colors.white : null),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: _goProfileEdit,
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white.withValues(alpha: 0.92), width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: (_user != null && _user!.avatar != null && _user!.avatar!.isNotEmpty)
                              ? Image.network(
                                  MobileApi.instance.imageUrl(_user!.avatar!),
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) => const DefaultAvatarImage(),
                                )
                              : (_user != null && (_user!.avatar == null || _user!.avatar!.isEmpty) && _user!.qq != null && _user!.qq!.isNotEmpty)
                                  ? Image.network(
                                      'https://q1.qlogo.cn/g?b=qq&nk=${_user!.qq}&s=100',
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) => const DefaultAvatarImage(),
                                    )
                                  : const DefaultAvatarImage(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _user != null && _user!.nickname.isNotEmpty
                                ? _user!.nickname
                                : (_user != null && _user!.username.isNotEmpty ? _user!.username : '登录'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: onBg,
                              shadows: hasBg ? const [Shadow(color: Colors.black38, blurRadius: 6)] : null,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _user != null ? _user!.groupLabel : '点击登录账号',
                            style: TextStyle(fontSize: 12, color: onBgSub),
                          ),
                          const SizedBox(height: 10),
                          GestureDetector(
                            onTap: _goProfileEdit,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: hasBg ? Colors.white.withValues(alpha: 0.20) : Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                              ),
                              child: Text(
                                '编辑个人信息',
                                style: TextStyle(fontSize: 12, color: onBg, fontWeight: FontWeight.w500),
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
        ],
      ),
    );

    if (!hasBg) return header;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: header,
    );
  }

  Widget _buildAccountAssetBlock() {
    final user = _user;
    final endTime = user?.userEndTime ?? 0;
    final vipActive = (user?.isVip ?? false);
    final vipText = vipActive
        ? 'VIP 至 ${DateTime.fromMillisecondsSinceEpoch(endTime * 1000, isUtc: true).toLocal().toString().split(' ').first}'
        : '未开通 VIP';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: LiquidGlass(
        radius: GlassPalette.radiusLg,
        blur: 14,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '积分 ${user?.userPoints ?? 0}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      context.pushSafe(
                        MaterialPageRoute(builder: (_) => const MemberPage()),
                      );
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          vipText,
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context).textTheme.bodySmall?.color,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right,
                          size: 13,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ElevatedButton.icon(
              icon: const Icon(Icons.workspace_premium_rounded, size: 16),
              label: const Text('会员中心'),
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _goRecharge,
            ),
          ],
        ),
      ),
    );
  }

  // 赞助卡片
  Widget _buildSponsorCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: const [
              Color(0xFFFA8BFF),
              Color(0xFF2BD2FF),
              Color(0xFF2BFF88),
            ],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 18),
                child: Text(
                  '支持我们，帮助平台持续运营',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            Container(
              margin: const EdgeInsets.only(right: 12),
              child: ElevatedButton(
                onPressed: _showSponsorDialog,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 10,
                  ),
                  elevation: 0,
                ),
                child: Text(
                  '赞助',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomMenus() {
    if (_customMenus.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 0, bottom: 12),
      child: Wrap(
        alignment: WrapAlignment.start,
        runSpacing: 14,
        children: _customMenus.map((menu) {
          final name = (menu['name'] ?? '').trim();
          final icon = (menu['icon'] ?? '').trim();
          final url = (menu['url'] ?? '').trim();
          return SizedBox(
            width: (MediaQuery.of(context).size.width) / 4,
            child: GestureDetector(
              onTap: () async {
                if (url.isEmpty) return;
                final uri = Uri.tryParse(url);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon.startsWith('http'))
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.network(
                        icon,
                        width: 28,
                        height: 28,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.apps_rounded,
                          color: Color(0xFF666666),
                          size: 28,
                        ),
                      ),
                    )
                  else
                    const Icon(
                      Icons.apps_rounded,
                      color: Color(0xFF666666),
                      size: 28,
                    ),
                  const SizedBox(height: 8),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF222222),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildQuickActions() {
    final List<Map<String, dynamic>> actions = [
      {'icon': Icons.favorite_rounded, 'label': '喜欢', 'key': 'ui_like_1'},
      {'icon': AppIcons.favorite, 'label': '收藏', 'key': 'ui_play_1'},
      {'icon': AppIcons.task, 'label': '任务中心', 'key': ''},
      {'icon': AppIcons.download, 'label': '我的下载', 'key': 'ui_play_3'},
      {'icon': AppIcons.settings, 'label': '设置中心', 'key': 'ui_mine_0'},
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: actions.map((action) {
          return Expanded(
            child: GestureDetector(
              onTap: () {
                switch (action['label']) {
                  case '喜欢':
                    _requireLogin(() {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const LikesPage()),
                      );
                    });
                    break;
                  case '收藏':
                    _goFavorites();
                    break;
                  case '我的下载':
                    _goDownloads();
                    break;
                  case '设置中心':
                    _goSettings();
                    break;
                  case '任务中心':
                    _goTaskCenter();
                    break;
                  default:
                    _showComingSoon(action['label'] as String);
                }
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomIcons.icon(
                    action['key'] as String? ?? '',
                    action['icon'] as IconData,
                    size: 32,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    action['label'] as String,
                    style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildHistoryBlock() {
    final seen = <String>{};
    final history = <WatchHistoryItem>[];
    for (final item in _history) {
      final id = item.videoId.trim();
      if (id.isEmpty || id == '0') continue;
      final title = item.videoTitle.trim();
      if (title.isEmpty || title == '未命名影片' || title == '未命名') continue;
      final key = '${item.mid}-$id';
      if (seen.add(key)) history.add(item);
      if (history.length >= 20) break;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _navigateToHistory,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
            child: Row(
              children: [
                Text(
                  '观看历史',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).textTheme.titleLarge?.color,
                  ),
                ),
                Spacer(),
                IconButton(
                  icon: Icon(Icons.chevron_right, color: Colors.grey),
                  onPressed: _navigateToHistory,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints(),
                ),
              ],
            ),
          ),
          Container(
            height: 108,
            margin: const EdgeInsets.only(top: 0),
            child: history.isEmpty
                ? Center(
                    child: Text(
                      '暂无历史记录',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: history.length,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemBuilder: (context, index) {
                      final item = history[index];
                      return GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () => openWatchHistoryDetail(context, item),
                        child: _buildHistoryItem(item),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryItem(WatchHistoryItem item) {
    String formatDuration(int seconds) {
      final m = (seconds ~/ 60).toString().padLeft(2, '0');
      final s = (seconds % 60).toString().padLeft(2, '0');
      return '$m:$s';
    }

    final isRead = item.mid == 2 || item.mid == 12;
    final typeLabel = switch (item.mid) {
      13 => '短剧',
      2 => '小说',
      12 => '漫画',
      _ => '剧集',
    };
    final progressText = isRead
        ? '已读第${item.episodeIndex + 1}章'
        : (item.durationSeconds > 0
              ? '${formatDuration(item.positionSeconds)}/${formatDuration(item.durationSeconds)}'
              : '已看${formatDuration(item.positionSeconds)}');
    final subText = isRead
        ? '第${item.episodeIndex + 1}章'
        : '第${item.episodeIndex + 1}集';
    final cover = MobileApi.instance.imageUrl(item.videoCover);
    final title = item.videoTitle.trim().isEmpty ? '未命名' : item.videoTitle;

    return Container(
      width: 108,
      margin: const EdgeInsets.only(right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: cover.isEmpty
                        ? const DefaultAvatarImage()
                        : Image.network(
                            cover,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return const DefaultAvatarImage();
                            },
                          ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.58),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        typeLabel,
                        style: const TextStyle(
                          fontSize: 9,
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(4, 10, 4, 3),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.55),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      child: Text(
                        progressText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).textTheme.bodyLarge?.color,
            ),
          ),
          Text(
            subText,
            style: const TextStyle(fontSize: 9, color: Colors.grey),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadUserData,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(bottom: isDesktopPlatform ? 0 : 78),
                  children: [
                    _buildProfileHeader(),
                    _buildAccountAssetBlock(),
                    _buildSponsorCard(),
                    _buildHistoryBlock(),
                    _buildQuickActions(),
                    _buildCustomMenus(),
                    AdsManager.instance.bannerAdWidget(
                      enabled: AdsConfig.adMineBannerEnabled,
                    ),
                    if (!isDesktopPlatform) const SizedBox(height: 4),
                  ],
                ),
              ),
      ),
    );
  }
}

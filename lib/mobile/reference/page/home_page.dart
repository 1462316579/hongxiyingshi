import 'package:idsfun/mobile/core/app_log.dart';
import 'package:flutter/material.dart';

import '../widgets/custom_ad_widget.dart';

import 'package:idsfun/mobile/reference/page/models/banner.dart';
import 'package:idsfun/mobile/reference/models/banner_model.dart';
import 'package:idsfun/mobile/reference/page/models/classify.dart'; // 导入分类模块
import 'package:idsfun/mobile/reference/services/api/ssl_management.dart'; // 引入OvoApiManager
import 'package:idsfun/mobile/reference/models/ads_model.dart'; // 广告位

import 'package:idsfun/mobile/reference/models/user_model.dart';
import 'package:idsfun/mobile/reference/page/models/color_models.dart';
import 'package:idsfun/mobile/reference/utils/platform_support.dart';
import 'package:idsfun/mobile/reference/widgets/fade_in.dart';
import 'package:idsfun/mobile/reference/widgets/glass_style.dart';
import 'package:idsfun/mobile/reference/widgets/scroll_away_header.dart';
import 'package:idsfun/mobile/core/navigation.dart';
import 'package:idsfun/mobile/pages/search_page.dart' as mobile_search;
import 'package:idsfun/mobile/pages/live_page.dart' as mobile_live;
import 'package:idsfun/mobile/pages/schedule_page.dart' as mobile_schedule;
import 'package:idsfun/mobile/pages/login_page.dart' as mobile_login;
import 'package:idsfun/mobile/pages/detail_page.dart' as mobile_detail;

// 自定义 TabBar 指示器，实现圆角效果
class RoundedRectIndicator extends Decoration {
  final BoxPainter _painter;

  RoundedRectIndicator({
    required Color color,
    required double radius,
    double thickness = 3.0, // 指示器厚度默认
  }) : _painter = _RoundedRectPainter(color, radius, thickness);

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _painter;
}

class _RoundedRectPainter extends BoxPainter {
  final Paint _paint;
  final double radius;
  final double thickness;

  _RoundedRectPainter(Color color, this.radius, this.thickness)
    : _paint = Paint()
        ..color = color
        ..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final Rect rect = offset & configuration.size!;
    final RRect rrect = RRect.fromRectAndCorners(
      Rect.fromLTWH(rect.left, rect.bottom - thickness, rect.width, thickness),
      topLeft: Radius.circular(radius),
      topRight: Radius.circular(radius),
      bottomLeft: Radius.circular(radius), // 如果也想要底部圆角，可以设置这里
      bottomRight: Radius.circular(radius), // 如果也想要底部圆角，可以设置这里1
    );
    canvas.drawRRect(rrect, _paint);
  }
}

class HomePreloadData {
  const HomePreloadData({
    required this.banners,
    required this.notice,
    required this.categories,
  });
  final List<BannerModel> banners;
  final String notice;
  final List<dynamic> categories;
}

/// 启动图阶段预加载首页数据，进入页面时可直接渲染。
class HomePagePreload {
  static HomePreloadData? data;
  static Future<HomePreloadData?>? _future;

  static Future<HomePreloadData?> start() => _future ??= _load();

  static Future<HomePreloadData?> _load() async {
    final api = OvoApiManager();
    final banners = <BannerModel>[];
    String notice = '';
    final categories = <dynamic>[
      {'type_id': 0, 'type_name': '推荐', 'type_en': 'featured'},
    ];
    try {
      final results = await Future.wait<dynamic>([
        api.getBanners().catchError((_) => <dynamic>[]),
        api
            .getNotices(page: 1, limit: 1)
            .catchError((_) => <String, dynamic>{}),
        api.getAllTypes().catchError((_) => <dynamic>[]),
      ]);

      final bannerData = (results[0] is List) ? results[0] as List : const [];
      for (var item in bannerData) {
        try {
          final raw = Map<String, dynamic>.from(item as Map);
          raw['image_url'] = api.resolveServerUrl(
            (raw['image_url'] ?? raw['vod_pic'] ?? raw['pic'] ?? '').toString(),
          );
          banners.add(BannerModel.fromJson(raw));
        } catch (_) {}
      }

      final noticeRes = results[1] is Map<String, dynamic>
          ? results[1] as Map<String, dynamic>
          : (results[1] is Map
                ? Map<String, dynamic>.from(results[1] as Map)
                : <String, dynamic>{});
      final list = noticeRes['list'] is List
          ? noticeRes['list'] as List
          : const [];
      if (list.isNotEmpty && list.first is Map) {
        final m = Map<String, dynamic>.from(list.first as Map);
        final title = (m['title'] ?? '').toString().trim();
        final intro = (m['intro'] ?? '').toString().trim();
        notice = title.isNotEmpty ? title : intro;
      }

      var apiCategories = (results[2] is List)
          ? List<dynamic>.from(results[2] as List)
          : <dynamic>[];
      if (apiCategories.isEmpty) {
        try {
          apiCategories = await api.getAllTypes(typeMid: 0);
        } catch (_) {}
      }
      categories.addAll(apiCategories);
    } catch (_) {}

    final hasUsefulData =
        banners.isNotEmpty || notice.isNotEmpty || categories.length > 1;
    data = hasUsefulData
        ? HomePreloadData(
            banners: banners,
            notice: notice,
            categories: categories,
          )
        : null;
    return data;
  }
}

class HomePage extends StatefulWidget {
  /// 头像点击后切换到“我的”页；具体索引由底部导航动态计算。
  final VoidCallback? onNavigateToProfile;
  final bool showLive;
  final bool active;

  const HomePage({
    super.key,
    this.onNavigateToProfile,
    this.showLive = false,
    this.active = true,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  // 修改为TickerProviderStateMixin
  final OvoApiManager _apiManager = OvoApiManager();
  final GlobalKey<RefreshIndicatorState> _refreshIndicatorKey =
      GlobalKey<RefreshIndicatorState>();

  // 用户信息
  User? _user;

  // Banner数据
  List<BannerModel> _banners = [];
  bool _loadingBanners = true;

  // 顶部公告（默认空，后端配置后显示）
  String _noticeText = '';

  // 分类数据
  List<dynamic> _categories = [];
  bool _loadingCategories = true;

  // 当前选中的分类索引
  int _selectedCategoryIndex = 0;

  // Tab控制器
  TabController? _tabController; // 修改为可空类型

  bool _didLoad = false;

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
    // 个人资料更新后自动刷新首页头像/昵称。
    UserStore().revision.addListener(_onUserChanged);
    // 首页插屏广告（受后台开关 + 插屏间隔控制）
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      AdsManager.instance.maybeShowHomeInsertAd();
    });
    if (widget.active) {
      _didLoad = true;
      final pre = HomePagePreload.data;
      if (pre != null) {
        _banners = pre.banners;
        _loadingBanners = pre.banners.isEmpty;
        _noticeText = pre.notice;
        _categories = pre.categories;
        _loadingCategories = false;
        _disposeTabController();
        _tabController = TabController(
          length: _categories.length,
          vsync: this,
          initialIndex: _selectedCategoryIndex < _categories.length
              ? _selectedCategoryIndex
              : 0,
        );
        _tabController!.addListener(_handleTabSelection);
        if (pre.banners.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _fetchBanners();
          });
        }
      } else {
        _applyPreloadOrFetch();
      }
    }
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && !_didLoad) {
      _didLoad = true;
      final pre = HomePagePreload.data;
      if (pre != null) {
        _applyPreloadedData(pre);
      } else {
        _applyPreloadOrFetch();
      }
    }
  }

  void _onUserChanged() {
    if (mounted) _loadUserInfo();
  }

  @override
  void dispose() {
    UserStore().revision.removeListener(_onUserChanged);
    _disposeTabController(); // 添加释放TabController的方法
    super.dispose();
  }

  // 释放TabController的方法
  void _disposeTabController() {
    _tabController?.removeListener(_handleTabSelection); // 移除监听器
    _tabController?.dispose();
    _tabController = null;
  }

  // Tab选择监听器
  void _handleTabSelection() {
    if (_tabController != null && !_tabController!.indexIsChanging) {
      setState(() {
        _selectedCategoryIndex = _tabController!.index;
      });
    }
  }

  // 加载用户信息（从UserStore）
  Future<void> _loadUserInfo() async {
    if (!mounted) return;
    setState(() {
      _user = UserStore().user;
    });
  }

  // 获取所有数据
  void _applyPreloadedData(HomePreloadData pre) {
    _disposeTabController();
    setState(() {
      _banners = pre.banners;
      _loadingBanners = pre.banners.isEmpty;
      _noticeText = pre.notice;
      _categories = pre.categories;
      _loadingCategories = false;
      _tabController = TabController(
        length: _categories.length,
        vsync: this,
        initialIndex: _selectedCategoryIndex < _categories.length
            ? _selectedCategoryIndex
            : 0,
      );
      _tabController!.addListener(_handleTabSelection);
    });
    // 预加载时轮播图可能因时序/网络拿到空，进入首页后补拉一次
    if (pre.banners.isEmpty) {
      _fetchBanners();
    }
  }

  Future<void> _applyPreloadOrFetch() async {
    final pre = HomePagePreload.data ?? await HomePagePreload.start();
    if (!mounted) return;
    if (pre != null && pre.categories.isNotEmpty) {
      _applyPreloadedData(pre);
      return;
    }
    await _fetchData();
  }

  Future<void> _fetchData() async {
    await Future.wait([_fetchCategories(), _fetchBanners(), _fetchNotice()]);
  }

  // 获取顶部公告
  Future<void> _fetchNotice() async {
    try {
      final result = await _apiManager.getNotices(page: 1, limit: 1);
      if (!mounted) return;
      final list = result['list'] is List ? result['list'] as List : const [];
      String text = '';
      if (list.isNotEmpty && list.first is Map) {
        final m = Map<String, dynamic>.from(list.first as Map);
        final title = (m['title'] ?? '').toString().trim();
        final intro = (m['intro'] ?? '').toString().trim();
        text = title.isNotEmpty ? title : intro;
      }
      setState(() {
        _noticeText = text;
      });
    } catch (e) {
      appLog('获取公告失败: $e');
      if (mounted) {
        setState(() {
          _noticeText = '';
        });
      }
    }
  }

  // 获取分类数据
  Future<void> _fetchCategories() async {
    if (!mounted) return;
    try {
      setState(() {
        _loadingCategories = true;
      });

      // 添加"推荐"作为第一个分类
      final List<dynamic> categories = [
        {'type_id': 0, 'type_name': '推荐', 'type_en': 'featured'},
      ];

      // 获取API分类数据
      var apiCategories = await _apiManager.getAllTypes();
      if (apiCategories.isEmpty) {
        try {
          apiCategories = await _apiManager.getAllTypes(typeMid: 0);
        } catch (_) {}
      }
      categories.addAll(apiCategories);

      setState(() {
        _categories = categories;
        _loadingCategories = false;

        // 先释放旧的TabController
        _disposeTabController();

        // 初始化新的Tab控制器
        _tabController = TabController(
          length: _categories.length,
          vsync: this,
          initialIndex: _selectedCategoryIndex < _categories.length
              ? _selectedCategoryIndex
              : 0,
        );

        // 监听Tab切换
        _tabController!.addListener(_handleTabSelection);
      });
    } catch (e) {
      appLog('获取分类数据失败: $e');
      setState(() {
        _loadingCategories = false;
        _categories = [
          {'type_id': 0, 'type_name': '推荐', 'type_en': 'featured'},
        ];

        // 先释放旧的TabController
        _disposeTabController();

        // 初始化新的Tab控制器
        _tabController = TabController(
          length: _categories.length,
          vsync: this,
          initialIndex: _selectedCategoryIndex < _categories.length
              ? _selectedCategoryIndex
              : 0,
        );

        // 监听Tab切换
        _tabController!.addListener(_handleTabSelection);
      });
    }
  }

  // 获取Banner数据
  Future<void> _fetchBanners() async {
    if (!mounted) return;
    try {
      setState(() {
        _loadingBanners = true;
      });

      final bannerData = await _apiManager.getBanners();
      if (!mounted) return;
      final List<BannerModel> banners = [];

      for (var item in bannerData) {
        try {
          // 后端 vod_pic 可能是相对路径，统一拼成可访问的绝对 URL。
          final raw = Map<String, dynamic>.from(item as Map);
          raw['image_url'] = _apiManager.resolveServerUrl(
            (raw['image_url'] ?? raw['vod_pic'] ?? raw['pic'] ?? '').toString(),
          );
          banners.add(BannerModel.fromJson(raw));
        } catch (e) {
          appLog('解析Banner数据失败: $e');
        }
      }

      setState(() {
        _banners = banners;
        _loadingBanners = false;
      });
    } catch (e) {
      appLog('获取Banner数据失败: $e');
      setState(() {
        _loadingBanners = false;
      });
    }
  }

  // 刷新数据
  Future<void> _refreshData() async {
    await _loadUserInfo();
    if (!mounted) return;
    await _fetchData();
  }

  // 导航到视频详情页
  void _navigateToVideoDetail(int vodId) {
    openGlassPage(context, mobile_detail.DetailPage(vodId: vodId));
  }

  // 导航到搜索页面
  void _navigateToSearch() {
    openGlassPage(context, const mobile_search.SearchPage(standalone: true));
  }

  // 导航到直播页面
  void _navigateToLive() {
    openGlassPage(context, const mobile_live.LivePage());
  }

  // 导航到排期表页面
  void _navigateToSchedule() {
    openGlassPage(context, const mobile_schedule.SchedulePage());
  }

  // 导航到登录页面
  void _navigateToLogin() {
    openGlassPage(context, const mobile_login.LoginPage()).then((value) {
      // 登录页返回后刷新用户信息
      _loadUserInfo();
    });
  }

  // 修改头像点击事件处理
  void _handleAvatarTap() {
    if (_user == null) {
      _navigateToLogin();
    } else {
      // 切换到"我的"页面
      widget.onNavigateToProfile?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          key: _refreshIndicatorKey,
          onRefresh: _refreshData,
          child: Column(
            children: [
              // 手机端筛选栏必须常驻，避免滚动列表后分类入口消失。
              () {
                final header = Container(
                  color: Colors.transparent,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_noticeText.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: GlassContainer(
                            borderRadius: 12,
                            blur: true,
                            blurSigma: 10,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.campaign_outlined,
                                  size: 16,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _noticeText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.85),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // 顶部导航栏 - 减小高度
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: _buildTopBar(),
                      ),

                      // 分类Tab栏
                      if (_loadingCategories)
                        const SizedBox(
                          height: 40,
                          child: Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 2.0,
                              color: Colors.blue,
                            ),
                          ),
                        )
                      else
                        _buildCategoryTabs(),
                    ],
                  ),
                );
                return isMobilePlatform
                    ? header
                    : ScrollAwayHeader(child: header);
              }(),

              // 内容区域
              Expanded(child: _buildContent()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    // 头像在左，搜索居中，直播和排期表在右。
    return Row(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: _buildAvatar(onTap: _handleAvatarTap),
        ),
        Expanded(child: _buildSearchField()),
        const SizedBox(width: 12),

        // 直播入口与底部导航共用后台模块开关。
        if (widget.showLive) ...[
          GestureDetector(
            onTap: _navigateToLive,
            child: Padding(
              padding: const EdgeInsets.all(4.0),
              child: Icon(
                Icons.live_tv_outlined,
                size: 26,
                color: Theme.of(context).iconTheme.color ?? Colors.black87,
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],

        // 排期表按钮
        GestureDetector(
          onTap: _navigateToSchedule,
          child: Padding(
            padding: const EdgeInsets.all(4.0),
            child: Icon(
              Icons.calendar_month,
              size: 26,
              color: Theme.of(context).iconTheme.color ?? Colors.black87,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchField() {
    return GestureDetector(
      onTap: _navigateToSearch,
      child: GlassContainer(
        borderRadius: 20,
        blur: true,
        blurSigma: 12,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(
              Icons.search,
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.45),
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '今天你想看些什么？',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.45),
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar({double size = 32, VoidCallback? onTap}) {
    final radius = size / 2;
    Widget avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFEEEEEE), width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child:
            (_user != null &&
                _user!.avatar != null &&
                _user!.avatar!.isNotEmpty)
            ? Image.network(
                _user!.avatar!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    Image.asset('assets/image/touxiang.jpg', fit: BoxFit.cover),
              )
            : (_user != null &&
                  (_user!.avatar == null || _user!.avatar!.isEmpty) &&
                  _user!.qq != null &&
                  _user!.qq!.isNotEmpty)
            ? Image.network(
                'https://q1.qlogo.cn/g?b=qq&nk=${_user!.qq}&s=100',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    Image.asset('assets/image/touxiang.jpg', fit: BoxFit.cover),
              )
            : Image.asset('assets/image/touxiang.jpg', fit: BoxFit.cover),
      ),
    );
    if (onTap == null) return avatar;
    return GestureDetector(onTap: onTap, child: avatar);
  }

  // 构建分类Tab栏 - 靠左对齐，无底部灰线，减小高度
  Widget _buildCategoryTabs() {
    if (_tabController == null) {
      return const SizedBox(height: 40); // 减小高度
    }

    // 直接返回TabBar，不使用任何包装容器
    return TabBar(
      controller: _tabController,
      isScrollable: true,
      labelColor: kPrimaryColor, // 蓝色
      unselectedLabelColor: Theme.of(context).colorScheme.onSurface
          .withValues(alpha: 0.72),
      labelStyle: const TextStyle(
        fontSize: 15, // 减小字体大小
        fontWeight: FontWeight.bold,
      ),
      unselectedLabelStyle: const TextStyle(
        fontSize: 15, // 减小字体大小
        fontWeight: FontWeight.normal,
      ),
      indicatorColor: kPrimaryColor, // 蓝色指示器
      indicatorWeight: 3,
      indicatorSize: TabBarIndicatorSize.label,
      indicatorPadding: const EdgeInsets.only(bottom: 0), // 调整指示器位置
      padding: const EdgeInsets.only(left: 16.0), // 修改：为TabBar整体添加左边距，您可以调整这个值
      labelPadding: const EdgeInsets.only(
        right: 24.0,
      ), // 修改：调整标签内边距，确保第一个标签与其他标签间隔一致
      tabAlignment: TabAlignment.start, // 确保Tab从左边开始排列
      // 移除点击时的灰色高亮效果
      overlayColor: WidgetStateProperty.all(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      tabs: _categories.map((category) {
        return Tab(
          height: 32, // 减小Tab高度
          text: category['type_name'],
        );
      }).toList(),
      // 移除底部分割线
      dividerColor: Colors.transparent, // 设置线为透明
      // 使用自定义的圆角指示器
      indicator: RoundedRectIndicator(
        color: const Color(0xFF00B0F0),
        radius: 8.0, // 圆角半径可以根据需要调整
        thickness: 3.0, // 指示器厚度
      ),
    );
  }

  // 构建内容区域
  Widget _buildContent() {
    if (_tabController == null) {
      return const SizedBox(); // 减小高度
    }
    return TabBarView(
      controller: _tabController,
      children: List.generate(_categories.length, (index) {
        if (index == 0) {
          // 精选Tab内容
          return FadeInScope(
            itemExtent: 260,
            initialCount: 20,
            child: RefreshIndicator(
              onRefresh: _refreshData,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 自定义广告：首页轮播(position=2)
                    CustomAdWidget(
                      position: 2,
                      height: 180,
                      margin: EdgeInsets.fromLTRB(8, 8, 8, 0),
                    ),
                    // Banner区域：后端未配置轮播图/轮播图广告时不显示
                    if (_loadingBanners || _banners.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: _loadingBanners
                            ? const SizedBox(
                                height: 200,
                                child: Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.0,
                                    color: Colors.blue,
                                  ),
                                ),
                              )
                            : FadeInItem(
                                index: 0,
                                child: BannerWidget(
                                  banners: _banners,
                                  height: 200,
                                  onBannerTap: _navigateToVideoDetail,
                                ),
                              ),
                      ),
                    // 推荐轮播图下面SDK广告位（避免连续堆叠多个广告位）
                    AdsManager.instance.bannerAdWidget(),
                    // 自定义广告：首页轮播下方广告(position=0)
                    CustomAdWidget(position: 0, height: 90),
                    // 自定义广告：首页轮播下方图标(position=1)
                    CustomAdWidget(position: 1, height: 70),
                    // 分类内容区域（每个分类下面添加SDK广告位）
                    for (int i = 1; i < _categories.length; i++)
                      if ((_categories[i]['type_pid'] ?? 0) == 0) ...[
                        if ((_categories[i]['type_name'] ?? '')
                            .toString()
                            .contains('电影'))
                          FadeInItem(
                            index: i + 1,
                            child: ClassifyModule(
                              title: '热播',
                              typeId: -1,
                              onItemTap: _navigateToVideoDetail,
                              onMoreTap: () {
                                _tabController?.animateTo(i);
                              },
                            ),
                          ),
                        if ((_categories[i]['type_name'] ?? '')
                            .toString()
                            .contains('电影'))
                          AdsManager.instance.bannerAdWidget(),
                        FadeInItem(
                          index: i + 1,
                          child: ClassifyModule(
                            title: _categories[i]['type_name'],
                            typeId: _categories[i]['type_id'],
                            onItemTap: _navigateToVideoDetail,
                            onMoreTap: () {
                              // 切换到对应TabBar分类
                              _tabController?.animateTo(i);
                            },
                          ),
                        ),
                        AdsManager.instance.bannerAdWidget(),
                      ],
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          );
        } else {
          // 其它分类内容区：顶部扩展筛选+视频列表
          final category = _categories[index];
          return Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: ClassifyWithFilterModule(
              typeId: category['type_id'],
              title: category['type_name'],
              active: _selectedCategoryIndex == index,
            ),
          );
        }
      }),
    );
  }
}

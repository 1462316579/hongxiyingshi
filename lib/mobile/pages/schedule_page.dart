import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/video.dart';
import '../core/navigation.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/poster_card.dart';
import '../widgets/state_views.dart';
import 'detail_page.dart';

/// 番剧更新排期表(按周一~周日分组)。
class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key});

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage>
    with SingleTickerProviderStateMixin {
  final _api = MobileApi.instance;
  late final TabController _tab;
  late final List<DateTime> _dates;
  final _bannerController = PageController();
  Timer? _bannerTimer;

  static const _cacheTtl = Duration(minutes: 10);
  static String? _cachedBase;
  static DateTime? _cachedAt;
  static int? _cachedWeekOffset;
  late final int _weekOffset;
  static Map<String, List<VideoItem>> _cachedData = const {};

  Map<String, List<VideoItem>> _data = const {};
  bool _loading = true;
  bool _fetching = false;
  String? _error;

  static const _weekdayNames = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    final isSunday = today.weekday == DateTime.sunday;
    _weekOffset = isSunday ? 1 : 0;
    final selectedTab = isSunday ? 0 : today.weekday - DateTime.monday;
    final startDay = isSunday ? today.day + 1 : today.day - selectedTab;
    _dates = List.generate(
      7,
      (i) => DateTime(today.year, today.month, startDay + i),
    );
    _tab = TabController(length: 7, vsync: this, initialIndex: selectedTab);
    final cachedAt = _cachedAt;
    if (_cachedBase == _api.baseUrl &&
        _cachedWeekOffset == _weekOffset &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _cacheTtl) {
      _data = _cachedData;
      _loading = false;
      _startBanner();
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerController.dispose();
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_fetching) return;
    _fetching = true;
    final base = _api.baseUrl;
    setState(() {
      _loading = _data.isEmpty;
      _error = null;
    });
    try {
      final data = await _api.fetchSchedule(weekOffset: _weekOffset);
      if (!mounted || _api.baseUrl != base) return;
      _cachedBase = base;
      _cachedWeekOffset = _weekOffset;
      _cachedAt = DateTime.now();
      _cachedData = data;
      setState(() => _data = data);
      _startBanner();
    } catch (e) {
      if (!mounted || _data.isNotEmpty) return;
      setState(() => _error = e.toString());
    } finally {
      _fetching = false;
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startBanner() {
    _bannerTimer?.cancel();
    final count = _data['banner']?.length ?? 0;
    if (count < 2) return;
    if (!_bannerController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _bannerController.hasClients &&
            _bannerController.page == 0) {
          _bannerController.jumpToPage(count * 5000);
        }
      });
    }
    _bannerTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted) return;
      if (!_bannerController.hasClients ||
          ModalRoute.of(context)?.isCurrent != true)
        return;
      if ((_bannerController.page ?? 0) >= count * 9999) {
        _bannerController.jumpToPage(count * 5000);
      }
      _bannerController.animateToPage(
        (_bannerController.page?.round() ?? count * 5000) + 1,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    });
  }

  Future<void> _refreshSchedule() {
    _cachedAt = null;
    return _load();
  }

  String _scheduleKey(int dayIndex) => '${dayIndex + 1 + 7 * _weekOffset}';

  List<VideoItem> _itemsFor(String key) {
    final dayIndex = (int.parse(key) - 1) % 7;
    final candidates = [
      key,
      'weekday$key',
      'week_$key',
      const [
        'monday',
        'tuesday',
        'wednesday',
        'thursday',
        'friday',
        'saturday',
        'sunday',
      ][dayIndex],
      _weekdayNames[dayIndex],
    ];
    for (final k in candidates) {
      final list = _data[k];
      if (list != null) return list;
    }
    return const [];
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
                  '更新排期',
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
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TabBar(
              controller: _tab,
              isScrollable: false,
              labelPadding: EdgeInsets.zero,
              indicatorSize: TabBarIndicatorSize.label,
              labelColor: GlassPalette.accent,
              unselectedLabelColor: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.72),
              indicatorColor: GlassPalette.accent,
              dividerColor: Colors.transparent,
              tabs: [
                for (var i = 0; i < 7; i++)
                  Tab(
                    height: 54,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _weekdayNames[i],
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_dates[i].month}/${_dates[i].day}',
                          style: const TextStyle(fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const GlassLoading()
                : _error != null
                ? GlassErrorView(message: _error!, onRetry: _load)
                : TabBarView(
                    controller: _tab,
                    children: [
                      for (var i = 0; i < 7; i++) _buildDay(_scheduleKey(i)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDay(String key) {
    final items = _itemsFor(key);
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refreshSchedule,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            GlassEmpty(message: '当日暂无更新', icon: Icons.calendar_today_outlined),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _refreshSchedule,
      child: GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 100),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.55,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final v = items[index];
          return PosterCard(
            video: v,
            badge: v.remarks.isNotEmpty ? v.remarks : null,
            onTap: () => openGlassPage(context, DetailPage(vodId: v.id)),
          );
        },
      ),
    );
  }
}

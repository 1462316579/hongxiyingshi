import 'package:flutter/material.dart';

import '../core/api/mobile_api.dart';
import '../core/models/json_utils.dart';
import '../core/session.dart';
import '../reference/ads/ads_config.dart';
import '../reference/models/ads_model.dart';
import '../theme/glass_theme.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/state_views.dart';

/// 每日签到、连续签到里程碑和积分任务。
class TaskCenterPage extends StatefulWidget {
  const TaskCenterPage({super.key});

  @override
  State<TaskCenterPage> createState() => _TaskCenterPageState();
}

class _TaskCenterPageState extends State<TaskCenterPage> {
  final MobileApi _api = MobileApi.instance;

  bool _loading = true;
  bool _signing = false;
  String? _error;
  int _points = 0;
  int _todayEarned = 0;
  Map<String, dynamic> _sign = const {};
  List<Map<String, dynamic>> _tasks = const [];
  List<Map<String, dynamic>> _milestones = const [];
  final Set<int> _claiming = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _api.fetchTaskList();
      if (!mounted) return;
      setState(() {
        _points = asInt(result['points']);
        _todayEarned = asInt(result['today_earned']);
        _sign = asMap(result['sign']);
        _tasks = asList(result['tasks'])
            .map(asMap)
            .where((item) => item.isNotEmpty)
            .where((item) => asInt(item['task_status'], 1) != 0)
            .toList(growable: false);
        _milestones = asList(result['milestones'] ?? _sign['milestones'])
            .map(asMap)
            .where((item) => item.isNotEmpty)
            .toList(growable: false);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _signIn() async {
    if (_signing) return;
    setState(() => _signing = true);
    try {
      final result = await _api.signIn();
      final reward = asInt(result['reward'] ?? result['points']);
      if (mounted) showGlassMessage(context, '签到成功，获得 $reward 积分');
      await Session.instance.refreshProfile();
      await _load();
    } catch (error) {
      if (mounted) showGlassMessage(context, '签到失败：$error');
    } finally {
      if (mounted) setState(() => _signing = false);
    }
  }

  Future<void> _claim(Map<String, dynamic> task) async {
    final id = asInt(task['id'] ?? task['task_id']);
    if (id <= 0 || _claiming.contains(id)) return;
    setState(() => _claiming.add(id));
    try {
      final result = await _api.claimTask(id);
      final points = asInt(result['points'] ?? result['reward']);
      if (mounted) {
        showGlassMessage(
          context,
          points > 0 ? '领取成功，获得 $points 积分' : '任务奖励已领取',
        );
      }
      await Session.instance.refreshProfile();
      await _load();
    } catch (error) {
      if (mounted) showGlassMessage(context, '领取失败：$error');
    } finally {
      if (mounted) setState(() => _claiming.remove(id));
    }
  }

  Future<void> _watchRewardAd() async {
    if (AdsConfig.adWatchRewardPoints <= 0 ||
        AdsConfig.adWatchRewardTimes <= 0) {
      if (mounted) showGlassMessage(context, '当前未开启签到激励视频奖励');
      return;
    }
    try {
      await AdsManager.instance.showRewardAd();
      final transId =
          'watch_${Session.instance.user?.id ?? 0}_${DateTime.now().millisecondsSinceEpoch}';
      final res = await _api.reportAdWatchReward(transId: transId);
      final msg = asString(res['msg'], '奖励已提交');
      if (mounted) showGlassMessage(context, msg);
      await Session.instance.refreshProfile();
      await _load();
    } catch (e) {
      if (mounted) showGlassMessage(context, '观看/领取失败：$e');
    }
  }

  Future<void> _claimMilestone(Map<String, dynamic> item) async {
    if (asInt(item['status']) != 1) return;
    final id = asInt(item['milestone_id'] ?? item['id']);
    if (id <= 0 || _claiming.contains(-id)) return;
    setState(() => _claiming.add(-id));
    try {
      final result = await _api.claimMilestone(id);
      final points = asInt(result['points']);
      if (mounted) showGlassMessage(context, '领取成功，获得 $points 积分');
      await Session.instance.refreshProfile();
      await _load();
    } catch (error) {
      if (mounted) showGlassMessage(context, '领取失败：$error');
    } finally {
      if (mounted) setState(() => _claiming.remove(-id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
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
                    '任务中心',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                GlassIconButton(
                  icon: Icons.refresh_rounded,
                  size: 40,
                  iconSize: 19,
                  onTap: _load,
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const GlassLoading(label: '正在加载任务')
                : _error != null
                ? GlassErrorView(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 80),
                      children: [
                        _buildPointsCard(),
                        const SizedBox(height: 14),
                        _buildSignCard(),
                        if (AdsConfig.adWatchRewardPoints > 0 &&
                            AdsConfig.adWatchRewardTimes > 0 &&
                            _tasks.any((t) {
                              final action = asString(
                                t['action'] ?? t['task_action'],
                              );
                              return action == 'watch_ad_points' ||
                                  (action.startsWith('watch_ad') &&
                                      action != 'watch_ad_member');
                            })) ...[
                          const SizedBox(height: 14),
                          _buildWatchRewardCard(),
                        ],
                        const SizedBox(height: 24),
                        SectionHeader(
                          title: '任务列表',
                          subtitle: '今日已额外获得 $_todayEarned 积分',
                        ),
                        if (_tasks.isEmpty)
                          const GlassEmpty(
                            message: '暂无任务',
                            icon: Icons.task_alt_rounded,
                          )
                        else
                          ..._tasks.map(_buildTaskCard),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildWatchRewardCard() {
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 12,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '观看激励视频领积分',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '每次 +${AdsConfig.adWatchRewardPoints} 积分，每日最多 ${AdsConfig.adWatchRewardTimes} 次',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.62),
                  ),
                ),
              ],
            ),
          ),
          GlassPill(
            label: '去观看',
            icon: Icons.play_circle_outline_rounded,
            selected: true,
            selectedColor: GlassPalette.accent,
            compact: true,
            onTap: _watchRewardAd,
          ),
        ],
      ),
    );
  }

  Widget _buildPointsCard() {
    return LiquidGlass(
      radius: GlassPalette.radiusLg,
      blur: 22,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: GlassPalette.primaryGradient,
            ),
            child: const Icon(
              Icons.stars_rounded,
              size: 29,
              color: Color(0xFF00131A),
            ),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '我的积分',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.68),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$_points',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSignCard() {
    final signed = asBool(_sign['signed'] ?? _sign['is_signed']);
    final continuous = asInt(_sign['continuous']);
    final total = asInt(_sign['days']);
    final month = asInt(_sign['month']);
    final reward = asInt(_sign['reward'] ?? _sign['points']);
    return LiquidGlass(
      radius: GlassPalette.radiusLg,
      blur: 16,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_month_rounded,
                color: GlassPalette.accent,
                size: 22,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  '每日签到',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              Text(
                '本月 $month 天',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '连续 $continuous 天 · 累计 $total 天',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.68),
            ),
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: signed ? '今日已签到' : '签到 +$reward 积分',
            icon: signed ? Icons.check_rounded : Icons.edit_calendar_rounded,
            loading: _signing,
            height: 44,
            onTap: signed || _signing ? null : _signIn,
          ),
          if (_milestones.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              '连续签到里程碑',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 82,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _milestones.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final item = _milestones[index];
                  final status = asInt(item['status']);
                  final days = asInt(item['days']);
                  final color = status == 2
                      ? GlassPalette.mint
                      : status == 1
                      ? GlassPalette.amber
                      : Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.35);
                  return GestureDetector(
                    onTap: status == 1 ? () => _claimMilestone(item) : null,
                    child: SizedBox(
                      width: 62,
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color.withValues(alpha: 0.15),
                              border: Border.all(color: color, width: 1.2),
                            ),
                            child: Center(
                              child: status == 2
                                  ? Icon(Icons.check_rounded, color: color)
                                  : Text(
                                      '$days',
                                      style: TextStyle(
                                        color: color,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '$days 天',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Theme.of(context).colorScheme.onSurface
                                  .withValues(alpha: 0.62),
                            ),
                          ),
                          Text(
                            status == 1
                                ? '领取 +${asInt(item['points'])}'
                                : '+${asInt(item['points'])}',
                            style: TextStyle(fontSize: 10, color: color),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTaskCard(Map<String, dynamic> task) {
    final id = asInt(task['id'] ?? task['task_id']);
    final status = asInt(task['status']);
    final target = asInt(task['target']);
    final progress = asInt(task['progress']);
    final claiming = _claiming.contains(id);
    final probability = asString(task['probability']);
    final title = asString(task['title'] ?? task['name'], '积分任务');
    final description = asString(task['description'] ?? task['desc']);
    return LiquidGlass(
      radius: GlassPalette.radiusMd,
      blur: 10,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              if (probability.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    '几率 $probability',
                    style: TextStyle(fontSize: 10, color: GlassPalette.violet),
                  ),
                ),
              Text(
                '+${asInt(task['points'])} 积分',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: GlassPalette.amber,
                ),
              ),
            ],
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              description,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.62),
              ),
            ),
          ],
          if (target > 0) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (progress / target).clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation(
                  status == 2 ? GlassPalette.mint : GlassPalette.accent,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '$progress / $target',
              style: TextStyle(
                fontSize: 10.5,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.45),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: GlassPill(
              label: claiming
                  ? '领取中…'
                  : status == 1
                  ? '领取奖励'
                  : status == 2
                  ? '已完成'
                  : '未完成',
              icon: status == 2 ? Icons.check_rounded : null,
              compact: true,
              selected: status == 1,
              selectedColor: status == 2
                  ? GlassPalette.mint
                  : GlassPalette.accent,
              onTap: status == 1 && !claiming ? () => _claim(task) : null,
            ),
          ),
        ],
      ),
    );
  }
}

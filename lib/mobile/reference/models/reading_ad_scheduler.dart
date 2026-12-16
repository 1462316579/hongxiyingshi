import 'dart:async';

import 'ads_model.dart';

/// 小说/漫画阅读插页广告调度器。
///
/// 规则：章节计数达到阈值后仅标记"待展示"，真正展示放在自然停顿点（章末/翻页间隙）。
/// 失败或无广告时静默放行，不阻断阅读。
class ReadingAdScheduler {
  ReadingAdScheduler({
    required this.chapterInterval,
    required this.minIntervalSeconds,
    this.maxPerSession = 0,
  });

  final int chapterInterval;
  final int minIntervalSeconds;
  final int maxPerSession; // 0 = 不限制

  int _chaptersRead = 0;
  int _pagesSinceLastAd = 0;
  int _shownCount = 0;
  bool _adPending = false;
  bool _showing = false;
  DateTime? _lastAdShowAt;
  int? _lastCountedChapterIndex;
  final DateTime _sessionStartedAt = DateTime.now();

  int get chaptersRead => _chaptersRead;
  bool get adPending => _adPending;
  int get shownCount => _shownCount;

  /// 完成一章阅读时调用（章节计数器）。按章节索引去重。
  void onChapterCompleted({int? chapterIndex}) {
    if (chapterIndex != null) {
      if (_lastCountedChapterIndex == chapterIndex) return;
      _lastCountedChapterIndex = chapterIndex;
    }
    _chaptersRead++;
    if (chapterInterval > 0 && _chaptersRead % chapterInterval == 0) {
      _adPending = true;
    }
  }

  /// 翻页时调用（可用于后续按页频控）。
  void onPageTurn() {
    _pagesSinceLastAd++;
  }

  bool _intervalAllowed() {
    final last = _lastAdShowAt;
    if (last == null) return true;
    return DateTime.now().difference(last).inSeconds >= minIntervalSeconds;
  }

  bool _sessionAllowed() {
    if (maxPerSession <= 0) return true;
    return _shownCount < maxPerSession;
  }

  /// 在自然停顿点尝试展示（章末/切章前后）。不阻塞阅读。
  Future<void> tryShowAtPausePoint({required String reason}) async {
    if (_showing || !_adPending) return;
    if (!_intervalAllowed() || !_sessionAllowed()) return;

    _showing = true;
    try {
      // 使用现有插屏广告链路；内部已处理未配置/加载失败。
      await AdsManager.instance.showInterstitialAd();
      _lastAdShowAt = DateTime.now();
      _shownCount++;
      _adPending = false;
      _pagesSinceLastAd = 0;
      // reason 仅用于调试语义（保留参数便于后续埋点）
      // ignore: avoid_print
      // print('ReadingAdScheduler shown: $reason');
    } catch (_) {
      // 加载/展示失败：静默放行，保留待触发状态到下一个停顿点。
    } finally {
      _showing = false;
    }
  }

  /// 强制重置（如切换书籍）。
  void reset() {
    _chaptersRead = 0;
    _pagesSinceLastAd = 0;
    _shownCount = 0;
    _adPending = false;
    _showing = false;
    _lastAdShowAt = null;
    _lastCountedChapterIndex = null;
  }
}

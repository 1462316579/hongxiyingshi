import 'package:flutter/material.dart';

/// 全局 UI 去重守卫。
///
/// 只拦截“上一次跳转/弹窗尚未完成”时的重复点击，不会阻止登录页返回后继续
/// 打开收藏页这类连续但不同的跳转。快速连点同一个按钮时，第一次 push /
/// showDialog 会立即占位，后续点击在当前路由完成前直接忽略。
class UiActionGuard {
  UiActionGuard._();

  static const Duration _minimumInterval = Duration(milliseconds: 120);

  static bool _navigating = false;
  static bool _showingDialog = false;
  static DateTime _lastNavigation = DateTime.fromMillisecondsSinceEpoch(0);
  static DateTime _lastDialog = DateTime.fromMillisecondsSinceEpoch(0);

  static bool _claim(
    bool active,
    DateTime last,
    void Function(DateTime) update,
  ) {
    final now = DateTime.now();
    if (active && now.difference(last) < _minimumInterval) return false;
    if (active) return false;
    update(now);
    return true;
  }

  static bool beginNavigation() =>
      _claim(_navigating, _lastNavigation, (value) {
        _navigating = true;
        _lastNavigation = value;
      });

  static void endNavigation() {
    _navigating = false;
  }

  static bool beginDialog() => _claim(_showingDialog, _lastDialog, (value) {
    _showingDialog = true;
    _lastDialog = value;
  });

  static void endDialog() {
    _showingDialog = false;
  }
}

/// 安全的 BuildContext 扩展：替代直接 Navigator.push / pushReplacement。
extension SafeNavigation on BuildContext {
  Future<T?> pushSafe<T extends Object?>(Route<T> route) async {
    if (!UiActionGuard.beginNavigation()) return null;
    try {
      return await Navigator.of(this).push<T>(route);
    } finally {
      UiActionGuard.endNavigation();
    }
  }

  Future<T?> pushReplacementSafe<T extends Object?, TO extends Object?>(
    Route<T> route, {
    TO? result,
  }) async {
    if (!UiActionGuard.beginNavigation()) return null;
    try {
      return await Navigator.of(this)
          .pushReplacement<T, TO>(route, result: result);
    } finally {
      UiActionGuard.endNavigation();
    }
  }
}

/// 适合先 pop 再 push 的场景：先保存 NavigatorState，避免弹窗 context 失效。
extension SafeNavigator on NavigatorState {
  Future<T?> pushSafe<T extends Object?>(Route<T> route) async {
    if (!UiActionGuard.beginNavigation()) return null;
    try {
      return await push<T>(route);
    } finally {
      UiActionGuard.endNavigation();
    }
  }
}

/// 安全的弹窗入口，同样防止快速连点叠加多个 AlertDialog。
extension SafeDialog on BuildContext {
  Future<T?> showSafeDialog<T>({
    required Widget Function(BuildContext) builder,
    bool barrierDismissible = true,
  }) async {
    if (!UiActionGuard.beginDialog()) return null;
    try {
      return await showDialog<T>(
        context: this,
        barrierDismissible: barrierDismissible,
        builder: builder,
      );
    } finally {
      UiActionGuard.endDialog();
    }
  }
}

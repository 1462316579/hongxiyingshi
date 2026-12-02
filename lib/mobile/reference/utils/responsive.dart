import 'package:flutter/material.dart';

/// 手机 / 平板 / 折叠屏的轻量响应式工具。
///
/// 只依赖 MediaQuery，不使用第三方包；折叠屏展开后宽度变化会直接触发重建。
class Responsive {
  Responsive._();

  static const double compactBreakpoint = 600;
  static const double expandedBreakpoint = 840;

  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compactBreakpoint;

  static bool isExpanded(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= expandedBreakpoint;

  static bool isFoldable(BuildContext context) =>
      MediaQuery.of(context).displayFeatures.isNotEmpty;

  /// 根据可用宽度计算网格列数。
  ///
  /// [compact] 是手机端列数；平板和折叠屏会按 [itemWidth] 自动增加列数。
  static int gridCount(
    BuildContext context, {
    int compact = 3,
    double itemWidth = 180,
    int max = 10,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < compactBreakpoint) return compact;
    final sideInset = width >= expandedBreakpoint ? 160.0 : 96.0;
    final available = (width - sideInset).clamp(320.0, width);
    final count = (available / itemWidth).floor();
    return count.clamp(compact, max).toInt();
  }
}

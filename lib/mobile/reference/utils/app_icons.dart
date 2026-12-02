import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

/// 全局图标表。
///
/// 统一使用第三方 Lucide 图标库，避免依赖 assets/icon 下的本地 PNG。
/// 导航图标使用常规（未选中）与加粗（选中）两套字形。
class AppIcons {
  AppIcons._();

  // 底部导航 / TV 导航（未选中 / 选中）
  static const IconData series = LucideIcons.tv;
  static const IconData seriesSelected = LucideIcons600.tv;
  static const IconData live = LucideIcons.radio;
  static const IconData liveSelected = LucideIcons600.radio;
  static const IconData novel = LucideIcons.bookOpen;
  static const IconData novelSelected = LucideIcons600.bookOpen;
  static const IconData comic = LucideIcons.book;
  static const IconData comicSelected = LucideIcons600.book;
  static const IconData watchTogether = LucideIcons.usersRound;
  static const IconData watchTogetherSelected = LucideIcons600.usersRound;
  static const IconData profile = LucideIcons.user;
  static const IconData profileSelected = LucideIcons600.user;

  // 我的页顶部操作
  static const IconData notifications = LucideIcons.bell;
  static const IconData scan = LucideIcons.scanLine;
  static const IconData theme = LucideIcons.sun;

  // 短剧模块（底部导航未选中 / 选中）
  static const IconData drama = LucideIcons.clapperboard;
  static const IconData dramaSelected = LucideIcons.clapperboard;

  // 我的页快捷入口
  static const IconData favorite = LucideIcons.bookmark;
  static const IconData task = LucideIcons.gift;
  static const IconData download = LucideIcons.download;
  static const IconData settings = LucideIcons.settings;

  // 剧集页
  static const IconData history = LucideIcons.history;
  static const IconData search = LucideIcons.search;

  // 播放器 / 视频详情
  static const IconData lock = LucideIcons.lock;
  static const IconData unlock = LucideIcons.unlock;
  static const IconData cast = LucideIcons.cast;
  static const IconData pip = Icons.picture_in_picture_alt;
  static const IconData more = LucideIcons.ellipsis;
  static const IconData play = LucideIcons.play;
  static const IconData pause = LucideIcons.pause;
  static const IconData fullscreen = LucideIcons.maximize;
  static const IconData fullscreenExit = LucideIcons.minimize;
  static const IconData next = LucideIcons.chevronRight;
  static const IconData danmakuOff = LucideIcons.messageCircle;
  static const IconData danmakuOn = LucideIcons600.messageCircle;
  static const IconData danmakuSettings = LucideIcons.slidersHorizontal;
  static const IconData typeTag = LucideIcons.tag;
  static const IconData favoriteOff = LucideIcons.heart;
  static const IconData favoriteOn = LucideIcons600.heart;
  static const IconData like = LucideIcons.thumbsUp;
  static const IconData share = LucideIcons.share2;

  // 电量
  static const IconData batteryCharging = LucideIcons.batteryCharging;
  static const IconData batteryEmpty = LucideIcons.battery;
  static const IconData batteryLow = LucideIcons.batteryLow;
  static const IconData batteryMedium = LucideIcons.batteryMedium;
  static const IconData batteryHigh = LucideIcons.batteryFull;
  static const IconData batteryFull = LucideIcons.batteryFull;
}

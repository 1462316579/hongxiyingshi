import 'package:flutter/foundation.dart';

/// 一起看房间列表刷新通知。
///
/// 房间列表页常驻在 HomeScreen 中，从视频详情页创建房间后 pop 回来不会触发
/// initState；通过全局 notifier 通知列表重新请求 /v1/watch/list。
final ValueNotifier<int> watchRoomRefresh = ValueNotifier<int>(0);

void notifyWatchRoomChanged() {
  watchRoomRefresh.value++;
}

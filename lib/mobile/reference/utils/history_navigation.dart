import 'package:flutter/material.dart';

import '../models/user_model.dart';
import '../../pages/comic_page.dart';
import '../../pages/drama_page.dart';
import '../../pages/novel_page.dart';
import '../page/vedios.dart';
import 'navigation_guard.dart';

/// 根据历史记录的 mid 打开对应模块详情页，避免小说/漫画/短剧记录误入剧集详情。
void openWatchHistoryDetail(BuildContext context, WatchHistoryItem item) {
  final id = int.tryParse(item.videoId) ?? 0;
  if (id <= 0) return;

  context.pushSafe(
    MaterialPageRoute(
      builder: (_) {
        switch (item.mid) {
          case 13:
            return DramaDetailPage(
              vodId: id,
              initialEpisodeIndex: item.episodeIndex,
              initialPlayFrom: item.playFrom,
            );
          case 2:
            return NovelReaderPage(
              artId: id,
              title: item.videoTitle,
              pic: item.videoCover,
              initialIndex: item.episodeIndex,
            );
          case 12:
            return ComicDetailPage(mangaId: id, title: item.videoTitle);
          default:
            return VideoDetailPage(
              vodId: id,
              initialEpisodeIndex: item.episodeIndex,
              initialPlayFrom: item.playFrom,
              initialPositionSeconds: item.positionSeconds,
            );
        }
      },
    ),
  );
}

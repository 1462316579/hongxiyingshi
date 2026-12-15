import 'package:flutter/material.dart';

import '../core/models/video.dart';
import '../core/download_service.dart';
import '../reference/page/vedios.dart';

export '../reference/page/vedios.dart' show VideoDetailPage;

/// Preserves the existing typed navigation API while using the reference
/// detail/player screen and its own episode selection UI.
class PlayerPage extends StatelessWidget {
  const PlayerPage({
    super.key,
    required this.detail,
    this.initialSourceIndex = 0,
    this.initialEpisodeIndex = 0,
  });

  final VideoDetail detail;
  final int initialSourceIndex;
  final int initialEpisodeIndex;

  @override
  Widget build(BuildContext context) => VideoDetailPage(
    vodId: detail.item.id,
    initialEpisodeIndex: initialEpisodeIndex,
    initialPlayFrom: initialSourceIndex < detail.playSources.length
        ? detail.playSources[initialSourceIndex].code
        : null,
  );

  static Future<void> startVideoDownload({
    required String vodName,
    required String vodId,
    required String vodPic,
    required String url,
    required String referer,
    required String episode,
    required String forceFormat,
    Map<String, String> headers = const {},
    int mid = 1,
    String contentType = 'video',
    List<String>? assetUrls,
  }) async {
    await DownloadService.instance.enqueueUrl(
      vodId: vodId,
      episode: episode,
      name: vodName,
      url: url,
      poster: vodPic,
    );
  }
}

Future<void> startVideoDownload({
  required String vodName,
  required String vodId,
  required String vodPic,
  required String url,
  required String referer,
  required String episode,
  required String forceFormat,
  Map<String, String> headers = const {},
  int mid = 1,
  String contentType = 'video',
  List<String>? assetUrls,
}) => PlayerPage.startVideoDownload(
  vodName: vodName,
  vodId: vodId,
  vodPic: vodPic,
  url: url,
  referer: referer,
  episode: episode,
  forceFormat: forceFormat,
  headers: headers,
  mid: mid,
  contentType: contentType,
  assetUrls: assetUrls,
);

class DownloadHelper {
  static List<Map<String, String>> getDownloadedEpisodesByVodId(
    String vodId, {
    int mid = 1,
  }) => DownloadService.instance.tasks
      .where(
        (task) =>
            task.vodId.toString() == vodId &&
            task.status == DownloadStatus.done,
      )
      .map(
        (task) => {
          'episode': task.episodeIndex.toString(),
          'localPath': task.savePath,
        },
      )
      .toList();
}

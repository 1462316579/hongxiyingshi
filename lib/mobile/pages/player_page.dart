import 'package:flutter/material.dart';

class PlayerPage extends StatelessWidget {
  const PlayerPage({
    super.key,
    required this.vodId,
    this.initialEpisodeIndex,
    this.initialSourceIndex,
    this.initialPlayFrom,
    this.initialPositionSeconds,
  });

  final int vodId;
  final int? initialEpisodeIndex;
  final int? initialSourceIndex;
  final String? initialPlayFrom;
  final int? initialPositionSeconds;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('播放')),
      body: const Center(child: Text('视频详情页已移除')),
    );
  }
}

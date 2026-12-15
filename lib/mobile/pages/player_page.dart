import 'package:flutter/material.dart';

import 'detail_page.dart';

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
  Widget build(BuildContext context) => DetailPage(vodId: vodId);
}

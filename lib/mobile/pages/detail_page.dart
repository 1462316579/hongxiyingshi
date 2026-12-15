import 'package:flutter/material.dart';

import '../reference/page/vedios.dart';

export '../reference/page/vedios.dart' show VideoDetailPage;

class DetailPage extends StatelessWidget {
  const DetailPage({super.key, required this.vodId});
  final int vodId;

  @override
  Widget build(BuildContext context) => VideoDetailPage(vodId: vodId);
}

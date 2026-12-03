import 'package:flutter/material.dart';

import '../reference/page/home_page.dart' as reference;

class HomePage extends StatelessWidget {
  const HomePage({super.key, this.onNavigateToProfile, this.showLive = false});
  final VoidCallback? onNavigateToProfile;
  final bool showLive;

  @override
  Widget build(BuildContext context) => reference.HomePage(
    onNavigateToProfile: onNavigateToProfile,
    showLive: showLive,
  );
}

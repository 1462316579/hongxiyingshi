import 'package:flutter/material.dart';

import '../reference/page/home_page.dart' as reference;

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    this.onNavigateToProfile,
    this.showLive = false,
    this.active = true,
  });
  final VoidCallback? onNavigateToProfile;
  final bool showLive;
  final bool active;

  @override
  Widget build(BuildContext context) => reference.HomePage(
    onNavigateToProfile: onNavigateToProfile,
    showLive: showLive,
    active: active,
  );
}

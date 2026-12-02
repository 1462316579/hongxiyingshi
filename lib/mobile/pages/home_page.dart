import 'package:flutter/material.dart';
import '../reference/page/home_page.dart' as reference;

class HomePage extends StatelessWidget {
  const HomePage({super.key, this.onNavigateToProfile});
  final VoidCallback? onNavigateToProfile;

  @override
  Widget build(BuildContext context) => reference.HomePage(
    onNavigateToProfile: onNavigateToProfile,
  );
}

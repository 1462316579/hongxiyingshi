import 'package:flutter/widgets.dart';

class AppLoadingGif extends StatelessWidget {
  const AppLoadingGif({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/image/loading.gif',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }
}

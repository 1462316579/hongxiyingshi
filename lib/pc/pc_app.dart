import 'dart:ui';

import 'package:flutter/material.dart';

/// PC 端（Windows / macOS / Linux）占位应用。
///
/// 按计划先完成 Android / iOS，PC 端后续再基于同一套 API 与液态玻璃设计
/// 语言实现。这里只提供可运行的启动页，避免桌面端构建失败。
class PcApp extends StatelessWidget {
  const PcApp({super.key});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF5EE7FF);
    return MaterialApp(
      title: 'idsfun PC',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF070B18),
        colorScheme: const ColorScheme.dark(
          primary: accent,
          secondary: Color(0xFF8B7BFF),
          surface: Color(0xFF111827),
        ),
      ),
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF070B18),
                    Color(0xFF0C1226),
                    Color(0xFF160F26),
                  ],
                ),
              ),
            ),
            Center(
              child: ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(28)),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 48, vertical: 40),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.desktop_windows_rounded,
                          size: 56,
                          color: accent,
                        ),
                        SizedBox(height: 18),
                        Text(
                          'idsfun PC 端开发中',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 10),
                        Text(
                          'Windows / macOS / Linux 版本将随后发布\n移动端（Android / iOS）已可运行',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.6,
                            color: Color(0xB3FFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

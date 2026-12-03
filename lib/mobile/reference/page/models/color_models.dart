import 'package:flutter/material.dart';

// 全局主题色
const Color kPrimaryColor = Color(0xFF00B0F0); // 主色
const Color kSecondaryColor = Color(0xFFADE2F3); // 辅助色
const Color kAccentColor = Color(0xFFFFA726); // 强调色（如橙色）
const Color kBackgroundColor = Colors.white; // 背景色
const Color kTextColor = Color(0xFFF0F4FF);
const Color kSecondaryTextColor = Color(0xFF5A6A80);

// 液态玻璃主题 token
const Color kDarkBackground = Color(0xFF101522);
const Color kGlassSurfaceLight = Color(0xDDF8FAFF);
const Color kGlassSurfaceDark = Color(0xD91A2238);
const Color kGlassBorderLight = Color(0xC7FFFFFF);
const Color kGlassBorderDark = Color(0x2EFFFFFF);

const LinearGradient kGlassLightGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    Color(0xFFEAF7FF),
    Color(0xFFF7F3FF),
    Color(0xFFFFF6EA),
  ],
);

const LinearGradient kGlassDarkGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    Color(0xFF0B1220),
    Color(0xFF151C31),
    Color(0xFF1C1428),
  ],
);

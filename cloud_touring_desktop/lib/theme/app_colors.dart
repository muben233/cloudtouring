import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // ── 品牌色 ──
  static const primary = Color(0xFF0F766E);
  static const onPrimary = Color(0xFFFFFFFF);
  static const secondary = Color(0xFF14B8A6);

  // ── 强调色 ──
  static const accent = Color(0xFFEA580C);

  // ── 表面色 ──
  static const background = Color(0xFFF0FDFA);
  static const surface = Color(0xFFFFFFFF);
  static const foreground = Color(0xFF134E4A);

  // ── 次级 ──
  static const muted = Color(0xFFE8F0F3);
  static const mutedFg = Color(0xFF64748B);
  static const border = Color(0xFF99F6E4);

  // ── 语义 ──
  static const destructive = Color(0xFFDC2626);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const aiLabel = Color(0xFF8B5CF6);

  // ── 地图路线循环色 ──
  static const dayColors = [
    Color(0xFF2196F3), // 蓝
    Color(0xFF4CAF50), // 绿
    Color(0xFF9C27B0), // 紫
    Color(0xFFF44336), // 红
    Color(0xFF009688), // 青
    Color(0xFFFFC107), // 黄
  ];

  // ── 评分色 ──
  static Color ratingColor(double rating) {
    if (rating >= 4.5) return const Color(0xFFDC2626);
    if (rating >= 4.0) return const Color(0xFFF97316);
    if (rating >= 3.5) return const Color(0xFFD97706);
    return const Color(0xFF9CA3AF);
  }
}

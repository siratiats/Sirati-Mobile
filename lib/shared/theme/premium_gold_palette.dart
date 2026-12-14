import 'package:flutter/material.dart';

/// Metallic Liquid-Glass gold emblem palette for `PremiumGoldRosette`.
///
/// Lives in the theme layer so widget code stays free of raw `Color` literals
/// and contrast tests can reference the exact painted seal stops.
abstract final class PremiumGoldPalette {
  static const Color haloCore = Color(0xFFF2BE42);
  static const Color haloOuter = Color(0xFFD99F20);

  static const Color sealChampagne = Color(0xFFFFECA6);
  static const Color darkModeSealGold = Color(0xFFE5B135);
  static const Color lightModeSealGold = Color(0xFF9E6B0C);
  static const Color sealDeepEdge = Color(0xFF7A4B04);

  static const Color glassWhite = Colors.white;
  static const Color glassWarmBounce = Color(0xFFFFF0B8);
  static const Color sheenWarm = Color(0xFFFFFAE6);

  static const Color rimMid = Color(0xFFFFE799);
  static const Color rimShadow = Color(0xFF704404);
  static const Color checkShadow = Color(0xFF5C3600);
}

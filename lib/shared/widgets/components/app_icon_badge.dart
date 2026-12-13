import 'package:flutter/material.dart';

import 'package:sirati/shared/theme/app_theme.dart';

/// Semantic color tones for [AppIconBadge], modeled after iOS system badges.
enum AppIconBadgeTone {
  teal,
  blue,
  purple,
  orange,
  green,
  amber,
  red,
  slate,
  neutral,
}

/// Vibrant iOS-style semantic squircle icon badge with high-contrast glyph.
class AppIconBadge extends StatelessWidget {
  const AppIconBadge({
    super.key,
    required this.icon,
    this.tone = AppIconBadgeTone.teal,
    this.size = 32,
    this.iconSize,
    this.radius,
    this.glyph,
  });

  final IconData icon;
  final AppIconBadgeTone tone;
  final double size;
  final double? iconSize;
  final double? radius;

  /// Optional animated/custom glyph widget replacing the default [Icon].
  final Widget? glyph;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final (bg, fg) = _colorsFor(c);
    final effectiveRadius = radius ?? size * 0.28;
    final effectiveIconSize = iconSize ?? size * 0.56;

    return SizedBox.square(
      dimension: size,
      child: Material(
        color: bg,
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(effectiveRadius),
        ),
        child: Center(
          child: glyph ??
              Icon(
                icon,
                size: effectiveIconSize,
                color: fg,
              ),
        ),
      ),
    );
  }

  (Color, Color) _colorsFor(SiratiColors c) {
    // Vibrant fills tuned so white glyphs (#FFFFFF / c.onPrimary) stay >= 4.5:1
    // in both Light and OLED Dark modes.
    switch (tone) {
      case AppIconBadgeTone.teal:
        return (c.primary, c.onPrimary);
      case AppIconBadgeTone.blue:
        return (
          const Color(0xFF0066CC), // ignore: hardcoded_color -- iOS blue badge fill (>= 4.5:1 with white)
          c.onPrimary,
        );
      case AppIconBadgeTone.purple:
        return (
          const Color(0xFF7B3FE4), // ignore: hardcoded_color -- iOS purple badge fill (>= 4.5:1 with white)
          c.onPrimary,
        );
      case AppIconBadgeTone.orange:
        return (
          const Color(0xFFC25400), // ignore: hardcoded_color -- iOS orange badge fill (>= 4.5:1 with white)
          c.onPrimary,
        );
      case AppIconBadgeTone.green:
        return (
          const Color(0xFF1F8238), // ignore: hardcoded_color -- iOS green badge fill (>= 4.5:1 with white)
          c.onPrimary,
        );
      case AppIconBadgeTone.amber:
        return (
          const Color(0xFFA66200), // ignore: hardcoded_color -- iOS amber badge fill (>= 4.5:1 with white)
          c.onPrimary,
        );
      case AppIconBadgeTone.red:
        return (
          const Color(0xFFD12F29), // ignore: hardcoded_color -- iOS red badge fill (>= 4.5:1 with white)
          c.onPrimary,
        );
      case AppIconBadgeTone.slate:
        return (
          c.surface.computeLuminance() > 0.5
              ? const Color(0xFF374147) // ignore: hardcoded_color -- unified dark grey badge fill (>= 9.5:1 with white)
              : const Color(0xFF32383D), // ignore: hardcoded_color -- dark-mode elevated slate badge fill (>= 10:1 with white)
          c.onPrimary,
        );
      case AppIconBadgeTone.neutral:
        return (c.surfaceContainer, c.textSecondary);
    }
  }
}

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
    this.softFill = false,
  });

  final IconData icon;
  final AppIconBadgeTone tone;
  final double size;
  final double? iconSize;
  final double? radius;

  /// Optional animated/custom glyph widget replacing the default [Icon].
  final Widget? glyph;

  /// Uses a soft translucent tint pedestal in Light Mode (ideal for full-color
  /// 3D ceramic icons so their own colors pop with high contrast).
  final bool softFill;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final (bg, fg) = _colorsFor(c);
    final effectiveRadius = radius ?? size * 0.28;
    final effectiveIconSize = iconSize ?? size * 0.56;

    if (softFill) {
      // Frameless floating 3D mode: no opaque square box or border so the 3D
      // ceramic object levitates cleanly over the card surface.
      return SizedBox.square(
        dimension: size,
        child: Material(
          type: MaterialType.transparency,
          shape: ContinuousRectangleBorder(
            borderRadius: BorderRadius.circular(effectiveRadius),
          ),
          child: Center(
            child: IconTheme(
              data: IconThemeData(
                color: fg,
                size: effectiveIconSize,
              ),
              child: glyph ??
                  Icon(
                    icon,
                    size: effectiveIconSize,
                    color: fg,
                  ),
            ),
          ),
        ),
      );
    }

    return SizedBox.square(
      dimension: size,
      child: Material(
        color: bg,
        shape: ContinuousRectangleBorder(
          borderRadius: BorderRadius.circular(effectiveRadius),
        ),
        child: Center(
          child: IconTheme(
            data: IconThemeData(
              color: fg,
              size: effectiveIconSize,
            ),
            child: glyph ??
                Icon(
                  icon,
                  size: effectiveIconSize,
                  color: fg,
                ),
          ),
        ),
      ),
    );
  }

  (Color, Color) _colorsFor(SiratiColors c) {
    final isDark = c.surface.computeLuminance() < 0.5;
    if (isDark) {
      // iOS 26 Dark Tinted-Glass squircles: soft 20% hue tint blended into
      // cardFill paired with a luminous desaturated glyph (>= 5.0:1 contrast).
      Color tinted(Color hue) =>
          Color.alphaBlend(hue.withValues(alpha: 0.20), c.cardFill);
      switch (tone) {
        case AppIconBadgeTone.teal:
          return (tinted(c.primary), c.primaryInk);
        case AppIconBadgeTone.blue:
          return (
            tinted(const Color(0xFF2E8BFF)), // ignore: hardcoded_color -- dark tinted blue badge
            const Color(0xFF72B5FF), // ignore: hardcoded_color -- >= 6.5:1 on tinted dark fill
          );
        case AppIconBadgeTone.purple:
          return (
            tinted(const Color(0xFF9C6BFF)), // ignore: hardcoded_color -- dark tinted purple badge
            const Color(0xFFC2A3FF), // ignore: hardcoded_color -- >= 6.5:1 on tinted dark fill
          );
        case AppIconBadgeTone.orange:
          return (
            tinted(const Color(0xFFFF8C38)), // ignore: hardcoded_color -- dark tinted orange badge
            const Color(0xFFFFB273), // ignore: hardcoded_color -- >= 7.0:1 on tinted dark fill
          );
        case AppIconBadgeTone.green:
          return (
            tinted(const Color(0xFF34C77B)), // ignore: hardcoded_color -- dark tinted green badge
            const Color(0xFF74DFA4), // ignore: hardcoded_color -- >= 7.5:1 on tinted dark fill
          );
        case AppIconBadgeTone.amber:
          return (
            tinted(const Color(0xFFE8B03C)), // ignore: hardcoded_color -- dark tinted amber badge
            const Color(0xFFF2C96B), // ignore: hardcoded_color -- >= 7.5:1 on tinted dark fill
          );
        case AppIconBadgeTone.red:
          return (
            tinted(const Color(0xFFF26B64)), // ignore: hardcoded_color -- dark tinted red badge
            const Color(0xFFFF9B95), // ignore: hardcoded_color -- >= 6.5:1 on tinted dark fill
          );
        case AppIconBadgeTone.slate:
          return (
            const Color(0xFF252A31), // ignore: hardcoded_color -- unified dark-mode slate badge fill (>= 11:1 with pearl ink)
            c.textPrimary,
          );
        case AppIconBadgeTone.neutral:
          return (c.surfaceContainer, c.textSecondary);
      }
    }

    // Light mode: vibrant iOS fills tuned so white glyphs stay >= 4.5:1.
    // When [softFill] is true (for full-color 3D ceramic icons), use a calm
    // 12% tinted pedestal so the 3D object's own colors pop cleanly.
    (Color, Color) lightPair(Color solid) => softFill
        ? (Color.alphaBlend(solid.withValues(alpha: 0.12), c.cardFill), solid)
        : (solid, c.onPrimary);

    switch (tone) {
      case AppIconBadgeTone.teal:
        return lightPair(c.primary);
      case AppIconBadgeTone.blue:
        return lightPair(
          const Color(0xFF0066CC), // ignore: hardcoded_color -- iOS blue badge fill (>= 4.5:1 with white)
        );
      case AppIconBadgeTone.purple:
        return lightPair(
          const Color(0xFF7B3FE4), // ignore: hardcoded_color -- iOS purple badge fill (>= 4.5:1 with white)
        );
      case AppIconBadgeTone.orange:
        return lightPair(
          const Color(0xFFC25400), // ignore: hardcoded_color -- iOS orange badge fill (>= 4.5:1 with white)
        );
      case AppIconBadgeTone.green:
        return lightPair(
          const Color(0xFF1F8238), // ignore: hardcoded_color -- iOS green badge fill (>= 4.5:1 with white)
        );
      case AppIconBadgeTone.amber:
        return lightPair(
          const Color(0xFFA66200), // ignore: hardcoded_color -- iOS amber badge fill (>= 4.5:1 with white)
        );
      case AppIconBadgeTone.red:
        return lightPair(
          const Color(0xFFD12F29), // ignore: hardcoded_color -- iOS red badge fill (>= 4.5:1 with white)
        );
      case AppIconBadgeTone.slate:
        return lightPair(
          const Color(0xFF374147), // ignore: hardcoded_color -- unified dark grey badge fill (>= 9.5:1 with white)
        );
      case AppIconBadgeTone.neutral:
        return (c.surfaceContainer, c.textSecondary);
    }
  }
}

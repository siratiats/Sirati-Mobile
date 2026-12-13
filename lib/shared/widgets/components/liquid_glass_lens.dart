import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Backdrop luminance density beneath floating glass capsules and lenses.
///
/// Driven from scroll depth (zero GPU pixel readbacks) so floating navigation
/// controls remain crisp when dense content scrolls underneath.
enum GlassBackdropTone {
  /// Floating over clean top/bottom margins.
  airy,

  /// Content scrolled beneath the glass capsule; deepens fill/scrim cleanly
  /// while preserving WCAG AA >= 4.5:1 contrast.
  dense,
}

/// Unified iOS 26/27 Liquid Glass selection lens shared across tab bars,
/// segmented pills, filter pills, and template docks.
///
/// Renders a clean filled capsule/squircle (`DecoratedBox` with [BoxDecoration]
/// so contrast probes evaluate [fill] deterministically), layered with a
/// directional specular bevel rim and `1/dpr` upper catchlight when glass is
/// active, and falling back cleanly to a firm theme `outline` edge in
/// [GlassSurface.solid] / high-contrast mode.
class LiquidGlassLens extends StatelessWidget {
  const LiquidGlassLens({
    super.key,
    this.surfaceKey,
    required this.fill,
    this.borderRadius,
    this.stretchX = 1.0,
    this.pressed = false,
    this.specular = true,
    this.borderColor,
    this.backdropTone = GlassBackdropTone.airy,
    this.child,
  });

  /// Optional key placed directly on the inner filled [DecoratedBox]
  /// (used by callers/tests that inspect the painted [BoxDecoration]).
  final Key? surfaceKey;

  /// Backing fill color behind any child label/icon.
  final Color fill;

  /// Pill corner radius; defaults to [AppRadius.capsuleAll].
  final BorderRadius? borderRadius;

  /// Horizontal velocity-coupled stretch multiplier during spring/scrub motion.
  final double stretchX;

  /// Active press or drag state, adding a subtle optical lift when motion is enabled.
  final bool pressed;

  /// Whether to draw the directional specular bevel & upper catchlight.
  final bool specular;

  /// Optional override for the glass-mode rim border color.
  final Color? borderColor;

  /// Scroll-driven backdrop density beneath the lens.
  final GlassBackdropTone backdropTone;

  final Widget? child;

  /// Resolves the effective lens fill for [tone], deepening translucent/tinted
  /// fills slightly when [tone] is [GlassBackdropTone.dense] while keeping
  /// opaque AA ink contrast intact.
  static Color resolveFill(
    Color baseFill, {
    GlassBackdropTone tone = GlassBackdropTone.airy,
  }) {
    if (tone == GlassBackdropTone.airy) return baseFill;
    final isLight = baseFill.computeLuminance() > 0.5;
    final scrimAlpha = isLight ? 0.035 : 0.14;
    final remain = 1.0 - scrimAlpha;
    final outAlpha = (scrimAlpha + baseFill.a * remain).clamp(0.0, 1.0);
    final scale = outAlpha <= 0 ? 0.0 : (baseFill.a * remain) / outAlpha;
    return baseFill.withValues(
      alpha: outAlpha,
      red: (baseFill.r * scale).clamp(0.0, 1.0),
      green: (baseFill.g * scale).clamp(0.0, 1.0),
      blue: (baseFill.b * scale).clamp(0.0, 1.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final reduce = MotionSettings.reduce(context);
    final solid = GlassSurface.solid(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = borderRadius ?? AppRadius.capsuleAll;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final strokeWidth = solid ? 1.0 : (1.0 / (dpr <= 0 ? 1.0 : dpr)).clamp(0.5, 1.0);
    final effectiveFill = solid ? fill : resolveFill(fill, tone: backdropTone);

    final rimColors = solid
        ? const <Color>[]
        : <Color>[
            borderColor ?? c.glassSpecularTop,
            c.glassSpecularMid.withValues(alpha: isDark ? 0.14 : 0.35),
            c.glassSpecularBottom.withValues(alpha: isDark ? 0.12 : 0.25),
          ];

    final catchlightBoost =
        backdropTone == GlassBackdropTone.dense ? 0.12 : 0.0;

    Widget content = DecoratedBox(
      key: surfaceKey,
      decoration: BoxDecoration(
        color: effectiveFill,
        borderRadius: radius,
        border: solid ? Border.all(color: c.outline, width: 1.0) : null,
      ),
      child: specular && !solid
          ? CustomPaint(
              foregroundPainter: _LiquidLensRimPainter(
                borderRadius: radius,
                strokeWidth: strokeWidth,
                rimColors: rimColors,
                catchlightColor: c.glassSpecularTop.withValues(
                  alpha: (c.glassSpecularTop.a *
                          ((pressed ? 0.96 : 0.80) + catchlightBoost))
                      .clamp(0.0, 1.0),
                ),
                catchlightWidth: strokeWidth,
              ),
              child: child ?? const SizedBox.expand(),
            )
          : (child ?? const SizedBox.shrink()),
    );

    final liftScale = pressed && !reduce ? 1.04 : 1.0;
    final velocitySquashY =
        reduce ? 1.0 : (1.0 - (stretchX - 1.0) * 0.30).clamp(0.94, 1.0);
    final effectiveX = reduce ? 1.0 : stretchX * liftScale;
    final effectiveY = reduce ? 1.0 : velocitySquashY * liftScale;
    if (effectiveX != 1.0 || effectiveY != 1.0) {
      content = Transform.scale(
        scaleX: effectiveX,
        scaleY: effectiveY,
        alignment: Alignment.center,
        child: content,
      );
    }
    return content;
  }
}

class _LiquidLensRimPainter extends CustomPainter {
  const _LiquidLensRimPainter({
    required this.borderRadius,
    required this.strokeWidth,
    required this.rimColors,
    required this.catchlightColor,
    required this.catchlightWidth,
  });

  final BorderRadius borderRadius;
  final double strokeWidth;
  final List<Color> rimColors;
  final Color catchlightColor;
  final double catchlightWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final half = strokeWidth / 2;
    final outer = borderRadius.toRRect(rect).deflate(half);
    if (outer.isEmpty) return;

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..isAntiAlias = true
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: rimColors,
        stops: const [0.0, 0.45, 1.0],
      ).createShader(rect);
    canvas.drawRRect(outer, rimPaint);

    // Crisp upper catchlight inset along the top edge of the lens.
    if (size.height >= 10 && size.width >= 24) {
      final inset = strokeWidth + 1.0;
      final catchRect = Rect.fromLTWH(
        inset,
        inset,
        size.width - inset * 2,
        (size.height * 0.45).clamp(4.0, size.height - inset * 2),
      );
      if (catchRect.width > 4 && catchRect.height > 2) {
        final topRRect = BorderRadius.vertical(
          top: borderRadius.topLeft,
        ).toRRect(catchRect);
        final path = Path()
          ..moveTo(topRRect.left + (topRRect.tlRadiusX * 0.4).clamp(6.0, catchRect.width * 0.2), topRRect.top)
          ..lineTo(topRRect.right - (topRRect.trRadiusX * 0.4).clamp(6.0, catchRect.width * 0.2), topRRect.top);
        final catchPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = catchlightWidth
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              catchlightColor.withValues(alpha: 0),
              catchlightColor,
              catchlightColor.withValues(alpha: 0),
            ],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(catchRect);
        canvas.drawPath(path, catchPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidLensRimPainter oldDelegate) =>
      borderRadius != oldDelegate.borderRadius ||
      strokeWidth != oldDelegate.strokeWidth ||
      catchlightColor != oldDelegate.catchlightColor ||
      catchlightWidth != oldDelegate.catchlightWidth ||
      !listEquals(rimColors, oldDelegate.rimColors);
}

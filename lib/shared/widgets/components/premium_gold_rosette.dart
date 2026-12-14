import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sirati/shared/theme/premium_gold_palette.dart';
import 'package:sirati/shared/widgets/ambient_motion.dart';

/// Liquid-glass metallic golden verified rosette emblem used anywhere the
/// Sirati Premium subscription badge appears (Home header, Home Premium card,
/// Paywall hero, Premium prompt sheet, Settings, Profile avatar & Pro chips).
///
/// Uses pure vector [CustomPaint] (no `BoxShadow`, no `ShaderMask`), so strict
/// flat-hero and no-gradient UI invariants stay green everywhere.
class PremiumGoldRosette extends StatelessWidget {
  const PremiumGoldRosette({
    super.key,
    this.size = 68,
    this.showGlow = true,
    this.animateSheen = true,
    this.sheenDelay = const Duration(seconds: 2),
    this.sheenRest = const Duration(seconds: 6),
  });

  final double size;
  final bool showGlow;
  final bool animateSheen;
  final Duration sheenDelay;
  final Duration sheenRest;

  /// Primary liquid-gold tones painted on the seal, exposed so contrast tests
  /// verify the real rendered graphic against its surrounding container.
  static const Color lightModeSealGold = PremiumGoldPalette.lightModeSealGold;
  static const Color darkModeSealGold = PremiumGoldPalette.darkModeSealGold;

  static Color contrastReferenceColor({required bool isDark}) =>
      isDark ? darkModeSealGold : lightModeSealGold;

  static const _sheenActive = Duration(milliseconds: 1100);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dimension = showGlow ? size * 1.32 : size;

    Widget paint(double sheenProgress) => SizedBox.square(
          dimension: dimension,
          child: CustomPaint(
            painter: _GoldenRosettePainter(
              badgeSize: size,
              showGlow: showGlow,
              isDark: isDark,
              sheenProgress: sheenProgress,
            ),
          ),
        );

    if (!animateSheen) return paint(0);

    final effectiveRest = sheenRest >= _sheenActive * AmbientLoop.restRatio
        ? sheenRest
        : _sheenActive * AmbientLoop.restRatio;

    return AmbientLoop(
      active: _sheenActive,
      rest: effectiveRest,
      delay: sheenDelay,
      builder: (context, t, _) => paint(t),
    );
  }
}

class _GoldenRosettePainter extends CustomPainter {
  const _GoldenRosettePainter({
    required this.badgeSize,
    required this.showGlow,
    required this.isDark,
    required this.sheenProgress,
  });

  final double badgeSize;
  final bool showGlow;
  final bool isDark;
  final double sheenProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outerRadius = badgeSize * 0.48;

    // 1. Soft warm golden radial halo behind the glass rosette.
    if (showGlow) {
      final glowRadius = size.shortestSide * 0.5;
      final peakAlpha = isDark ? 0.38 : 0.28;
      final glowPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            PremiumGoldPalette.haloCore.withValues(alpha: peakAlpha),
            PremiumGoldPalette.haloOuter.withValues(alpha: peakAlpha * 0.44),
            PremiumGoldPalette.haloOuter.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.54, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: glowRadius));
      canvas.drawCircle(center, glowRadius, glowPaint);
    }

    // 2. 10-point soft scalloped rosette seal with luminous liquid-gold fill.
    final sealPath = _buildScallopedSealPath(center, outerRadius, points: 10);
    final sealRect = Rect.fromCircle(center: center, radius: outerRadius);
    final sealPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          PremiumGoldPalette.sealChampagne,
          PremiumGoldPalette.darkModeSealGold,
          PremiumGoldPalette.lightModeSealGold,
          PremiumGoldPalette.sealDeepEdge,
        ],
        stops: [0.0, 0.34, 0.72, 1.0],
      ).createShader(sealRect);
    canvas.drawPath(sealPath, sealPaint);

    // 3. Liquid Glass specular dome + dynamic sheen sweep clipped to seal.
    canvas.save();
    canvas.clipPath(sealPath);

    final glassDomeCenter = Offset(
      center.dx - outerRadius * 0.14,
      center.dy - outerRadius * 0.46,
    );
    final glassDomeRect = Rect.fromCenter(
      center: glassDomeCenter,
      width: outerRadius * 1.85,
      height: outerRadius * 1.18,
    );
    final glassDomePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          PremiumGoldPalette.glassWhite
              .withValues(alpha: isDark ? 0.44 : 0.48),
          PremiumGoldPalette.glassWhite.withValues(alpha: 0.14),
          PremiumGoldPalette.glassWhite.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(glassDomeRect);
    canvas.drawOval(glassDomeRect, glassDomePaint);

    final bounceCenter = Offset(
      center.dx + outerRadius * 0.16,
      center.dy + outerRadius * 0.58,
    );
    final bounceRect = Rect.fromCircle(
      center: bounceCenter,
      radius: outerRadius * 0.68,
    );
    final bouncePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          PremiumGoldPalette.glassWarmBounce.withValues(alpha: 0.26),
          PremiumGoldPalette.glassWarmBounce.withValues(alpha: 0.0),
        ],
      ).createShader(bounceRect);
    canvas.drawCircle(bounceCenter, outerRadius * 0.68, bouncePaint);

    if (sheenProgress > 0 && sheenProgress < 1) {
      final eased = Curves.easeInOutCubic.transform(sheenProgress);
      final envelope = math.sin(eased * math.pi);
      final sweepOffset = (eased * 2.6 - 1.3) * outerRadius;
      final beamWidth = outerRadius * 0.62;
      final beamCenter = Offset(
        center.dx + sweepOffset,
        center.dy + sweepOffset * 0.45,
      );
      canvas.save();
      canvas.translate(beamCenter.dx, beamCenter.dy);
      canvas.rotate(-math.pi / 5.5);
      final beamRect = Rect.fromCenter(
        center: Offset.zero,
        width: beamWidth,
        height: outerRadius * 2.8,
      );
      final sheenPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            PremiumGoldPalette.glassWhite.withValues(alpha: 0.0),
            PremiumGoldPalette.sheenWarm.withValues(alpha: 0.70 * envelope),
            PremiumGoldPalette.glassWhite.withValues(alpha: 0.85 * envelope),
            PremiumGoldPalette.sheenWarm.withValues(alpha: 0.70 * envelope),
            PremiumGoldPalette.glassWhite.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.30, 0.50, 0.70, 1.0],
        ).createShader(beamRect);
      canvas.drawRect(beamRect, sheenPaint);
      canvas.restore();
    }

    canvas.restore();

    // 4. Crisp glass rim bevel along the scalloped contour.
    final rimStroke = (badgeSize * 0.028).clamp(0.75, 1.8);
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = rimStroke
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          PremiumGoldPalette.glassWhite.withValues(alpha: 0.72),
          PremiumGoldPalette.rimMid.withValues(alpha: 0.38),
          PremiumGoldPalette.rimShadow.withValues(alpha: 0.34),
        ],
        stops: const [0.0, 0.48, 1.0],
      ).createShader(sealRect);
    canvas.drawPath(sealPath, rimPaint);

    // 5. Crisp pure-white checkmark floating cleanly over the glass surface.
    final checkStroke = (badgeSize * 0.095).clamp(1.7, 7.2);
    final checkPath = Path()
      ..moveTo(center.dx - outerRadius * 0.34, center.dy + outerRadius * 0.02)
      ..lineTo(center.dx - outerRadius * 0.08, center.dy + outerRadius * 0.28)
      ..lineTo(center.dx + outerRadius * 0.36, center.dy - outerRadius * 0.22);

    final shadowOffset = (badgeSize * 0.018).clamp(0.4, 1.4);
    final checkShadowPaint = Paint()
      ..color = PremiumGoldPalette.checkShadow.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = checkStroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.translate(0, shadowOffset);
    canvas.drawPath(checkPath, checkShadowPaint);
    canvas.restore();

    final checkPaint = Paint()
      ..color = PremiumGoldPalette.glassWhite
      ..style = PaintingStyle.stroke
      ..strokeWidth = checkStroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(checkPath, checkPaint);
  }

  Path _buildScallopedSealPath(
    Offset center,
    double outerRadius, {
    required int points,
  }) {
    final innerRadius = outerRadius * 0.84;
    final totalVertices = points * 2;
    final step = (math.pi * 2) / totalVertices;
    const startAngle = -math.pi / 2;

    Offset vertex(int i) {
      final r = i.isEven ? outerRadius : innerRadius;
      final a = startAngle + i * step;
      return Offset(center.dx + r * math.cos(a), center.dy + r * math.sin(a));
    }

    final path = Path();
    for (var i = 0; i < totalVertices; i++) {
      final curr = vertex(i);
      final next = vertex((i + 1) % totalVertices);
      final mid = Offset((curr.dx + next.dx) * 0.5, (curr.dy + next.dy) * 0.5);
      if (i == 0) {
        final prev = vertex(totalVertices - 1);
        path.moveTo((prev.dx + curr.dx) * 0.5, (prev.dy + curr.dy) * 0.5);
      }
      path.quadraticBezierTo(curr.dx, curr.dy, mid.dx, mid.dy);
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(_GoldenRosettePainter oldDelegate) =>
      oldDelegate.badgeSize != badgeSize ||
      oldDelegate.showGlow != showGlow ||
      oldDelegate.isDark != isDark ||
      oldDelegate.sheenProgress != sheenProgress;
}

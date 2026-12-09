import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Signature Motion Pillar #1 — **Tactile Paper Unfold**.
///
/// Gently unfolds its [child] on mount and whenever [unfoldKey] changes,
/// combining a subtle 3D perspective X-tilt (`2.5° -> 0°`), scale
/// (`0.985 -> 1.0`), and opacity fade over [duration] (`340ms`) on
/// [MotionCurves.expoOut].
///
/// Isolated in a [RepaintBoundary] for 120Hz fluidity and snaps immediately
/// without animating when [MotionSettings.reduce] is active.
class PaperUnfoldTransition extends StatefulWidget {
  const PaperUnfoldTransition({
    super.key,
    this.unfoldKey,
    required this.child,
    this.duration = defaultDuration,
    this.alignment = Alignment.topCenter,
  });

  /// Default unfold duration.
  static const Duration defaultDuration = Duration(milliseconds: 340);

  /// Initial paper fold angle in radians (`2.5°`).
  static const double initialTiltRadians = 2.5 * math.pi / 180.0;

  /// Initial subtle scale before settling to `1.0`.
  static const double initialScale = 0.985;

  /// Perspective entry `m[3, 2]` for subtle 3D depth.
  static const double perspective = 0.001;

  /// Changing this value replays the tactile paper unfold.
  final Object? unfoldKey;
  final Widget child;
  final Duration duration;
  final AlignmentGeometry alignment;

  @override
  State<PaperUnfoldTransition> createState() => _PaperUnfoldTransitionState();
}

class _PaperUnfoldTransitionState extends State<PaperUnfoldTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curve;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _curve = CurvedAnimation(
      parent: _controller,
      curve: MotionCurves.expoOut,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MotionSettings.reduce(context);
    if (!_initialized) {
      _initialized = true;
      if (reduce) {
        _controller.value = 1.0;
      } else {
        unawaited(_controller.forward(from: 0.0));
      }
    } else if (reduce && _controller.value != 1.0) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant PaperUnfoldTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (oldWidget.unfoldKey != widget.unfoldKey) {
      if (MotionSettings.reduce(context)) {
        _controller.value = 1.0;
      } else {
        unawaited(_controller.forward(from: 0.0));
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MotionSettings.reduce(context)) {
      return RepaintBoundary(child: widget.child);
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _curve,
        child: widget.child,
        builder: (context, child) {
          final t = _curve.value.clamp(0.0, 1.0);
          final angleX = PaperUnfoldTransition.initialTiltRadians * (1.0 - t);
          final scale = PaperUnfoldTransition.initialScale +
              (1.0 - PaperUnfoldTransition.initialScale) * t;
          final matrix = Matrix4.identity()
            ..setEntry(3, 2, PaperUnfoldTransition.perspective)
            ..rotateX(angleX)
            ..multiply(Matrix4.diagonal3Values(scale, scale, 1.0));

          return Transform(
            alignment: widget.alignment,
            transform: matrix,
            child: Opacity(
              opacity: t,
              child: child,
            ),
          );
        },
      ),
    );
  }
}

/// Signature Motion Pillar #2 — **Executive ATS Seal Stamp**.
///
/// A refined circular executive ATS readiness seal using Sirati's accessible
/// success token pair (`c.successLight` fill, `c.success` crisp ring,
/// `c.onSuccessContainer` ink/icon >= 4.5:1 WCAG AA in light & dark themes,
/// zero colored glow shadows).
///
/// Drops in once with ink-stamp physics (`scale 1.45 -> 0.96 -> 1.0`,
/// `-0.07 rad` resting tilt) and fires [HapticFeedback.mediumImpact] gated by
/// `!MotionSettings.reduce(context)`. Snaps cleanly under reduced motion.
class ExecutiveSealStamp extends StatefulWidget {
  const ExecutiveSealStamp({
    super.key,
    this.label,
    this.duration = defaultDuration,
  });

  /// Stable test & integration key for the executive ATS stamp.
  static const stampKey = ValueKey('executive-ats-stamp');

  /// Default ink-stamp drop-in duration.
  static const Duration defaultDuration = Duration(milliseconds: 420);

  /// Subtle executive ink-stamp resting tilt in radians.
  static const double tiltRadians = -0.07;

  /// Optional custom label. Defaults to `"ATS Ready"` / `"جاهزة لـ ATS"`
  /// resolved via [AppLocale.isEnglish].
  final String? label;
  final Duration duration;

  @override
  State<ExecutiveSealStamp> createState() => _ExecutiveSealStampState();
}

class _ExecutiveSealStampState extends State<ExecutiveSealStamp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final CurvedAnimation _opacity;

  bool _initialized = false;
  bool _hapticFired = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.45, end: 0.96)
            .chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 62,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.96, end: 1.0)
            .chain(CurveTween(curve: MotionCurves.expoOut)),
        weight: 38,
      ),
    ]).animate(_controller);
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.4, curve: Curves.easeOut),
    );
    _controller.addListener(_handleImpactHaptic);
  }

  void _handleImpactHaptic() {
    if (_hapticFired || _controller.value < 0.62) return;
    _hapticFired = true;
    unawaited(HapticFeedback.mediumImpact());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MotionSettings.reduce(context);
    if (!_initialized) {
      _initialized = true;
      if (reduce) {
        _hapticFired = true;
        _controller.value = 1.0;
      } else {
        unawaited(_controller.forward(from: 0.0));
      }
    } else if (reduce && _controller.value != 1.0) {
      _hapticFired = true;
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant ExecutiveSealStamp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleImpactHaptic);
    _opacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final reduce = MotionSettings.reduce(context);
    final effectiveLabel = widget.label ??
        (AppLocale.isEnglish(context) ? 'ATS Ready' : 'جاهزة لـ ATS');

    // Scale diameter smoothly with text scale while keeping the stamp
    // overflow-safe at 320px width + 2.0x text scale.
    final textScale =
        (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, 2.0);
    final targetDiameter = (84.0 * textScale).clamp(84.0, 144.0);

    final stampBody = LayoutBuilder(
      builder: (context, constraints) {
        final maxSide = constraints.maxWidth.isFinite
            ? math.min(targetDiameter, constraints.maxWidth)
            : targetDiameter;
        final diameter = math.max(56.0, maxSide);

        return SizedBox.square(
          dimension: diameter,
          child: DecoratedBox(
            key: ExecutiveSealStamp.stampKey,
            decoration: BoxDecoration(
              color: c.successLight,
              shape: BoxShape.circle,
              border: Border.all(color: c.success, width: 1.75),
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: c.success.withValues(alpha: 0.45),
                    width: 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.max(40.0, diameter - 22.0),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: c.onSuccessContainer,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            effectiveLabel,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.of(
                              context,
                              AppTypography.labelSm,
                              color: c.onSuccessContainer,
                            ).copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    final semanticStamp = Semantics(
      container: true,
      label: effectiveLabel,
      child: stampBody,
    );

    if (reduce) {
      return RepaintBoundary(
        child: Transform.rotate(
          angle: ExecutiveSealStamp.tiltRadians,
          child: semanticStamp,
        ),
      );
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        child: semanticStamp,
        builder: (context, child) {
          return Opacity(
            opacity: _opacity.value.clamp(0.0, 1.0),
            child: Transform.rotate(
              angle: ExecutiveSealStamp.tiltRadians,
              child: Transform.scale(
                scale: _scale.value,
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Signature Motion Pillar #8 — **Minimalist Geometric Spark**.
///
/// A lightweight 12-particle [CustomPainter] burst (`900ms`,
/// [MotionCurves.expoOut]) using Sirati's brand tokens (`c.primary`,
/// `c.amberAccent`, `c.success`) with zero blur/glow shadows.
///
/// Fires whenever [trigger] increments above `0`. Completely no-op when
/// [MotionSettings.reduce] is true or `trigger == 0`.
class GeometricSparkBurst extends StatefulWidget {
  const GeometricSparkBurst({
    super.key,
    required this.trigger,
    this.duration = defaultDuration,
    this.origin = Alignment.center,
  });

  /// Default burst duration.
  static const Duration defaultDuration = Duration(milliseconds: 900);

  /// Number of minimalist geometric particles.
  static const int particleCount = 12;

  /// Monotonically incremented counter that triggers a fresh burst.
  /// `0` is a complete no-op.
  final int trigger;
  final Duration duration;
  final Alignment origin;

  @override
  State<GeometricSparkBurst> createState() => _GeometricSparkBurstState();
}

class _GeometricSparkBurstState extends State<GeometricSparkBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curve;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _curve = CurvedAnimation(
      parent: _controller,
      curve: MotionCurves.expoOut,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MotionSettings.reduce(context);
    if (!_initialized) {
      _initialized = true;
      if (!reduce && widget.trigger > 0) {
        unawaited(_controller.forward(from: 0.0));
      }
    } else if (reduce && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0.0;
    }
  }

  @override
  void didUpdateWidget(covariant GeometricSparkBurst oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (widget.trigger > oldWidget.trigger && widget.trigger > 0) {
      if (!MotionSettings.reduce(context)) {
        unawaited(_controller.forward(from: 0.0));
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MotionSettings.reduce(context) || widget.trigger <= 0) {
      return const SizedBox.shrink();
    }

    final c = context.sirati;
    final palette = <Color>[c.primary, c.amberAccent, c.success];

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (!_controller.isAnimating &&
              (_controller.value == 0.0 || _controller.value == 1.0)) {
            return const SizedBox.shrink();
          }
          return CustomPaint(
            painter: _GeometricSparkPainter(
              progress: _curve.value.clamp(0.0, 1.0),
              palette: palette,
              origin: widget.origin,
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _GeometricSparkPainter extends CustomPainter {
  const _GeometricSparkPainter({
    required this.progress,
    required this.palette,
    required this.origin,
  });

  final double progress;
  final List<Color> palette;
  final Alignment origin;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0 || progress >= 1.0 || size.isEmpty) return;

    final center = origin.alongSize(size);
    final maxRadius = (math.min(size.width, size.height) * 0.36)
        .clamp(48.0, 140.0);

    // Crisp fade-in then smooth fade-out.
    final alpha = progress < 0.18
        ? (progress / 0.18)
        : (1.0 - ((progress - 0.18) / 0.82)).clamp(0.0, 1.0);
    if (alpha <= 0.0) return;

    final scale = 1.0 - 0.65 * progress;
    final paint = Paint()..style = PaintingStyle.fill;

    for (var i = 0; i < GeometricSparkBurst.particleCount; i++) {
      final baseAngle =
          (2 * math.pi * i) / GeometricSparkBurst.particleCount - math.pi / 2;
      // Subtle deterministic stagger in angle and radial reach.
      final angleOffset = (i.isEven ? 0.08 : -0.06);
      final angle = baseAngle + angleOffset;
      final reachFactor = 0.72 + ((i % 3) * 0.14);
      final distance = maxRadius * reachFactor * progress;
      final gravityY = 14.0 * progress * progress;

      final dx = center.dx + math.cos(angle) * distance;
      final dy = center.dy + math.sin(angle) * distance + gravityY;

      final color = palette[i % palette.length];
      paint.color = color.withValues(alpha: alpha);

      canvas.save();
      canvas.translate(dx, dy);

      switch (i % 3) {
        case 0:
          // Crisp rotated diamond.
          final side = 6.5 * scale;
          canvas.rotate(angle + progress * 1.4);
          canvas.drawRect(
            Rect.fromCenter(center: Offset.zero, width: side, height: side),
            paint,
          );
        case 1:
          // Minimalist circle dot.
          canvas.drawCircle(Offset.zero, 3.6 * scale, paint);
        case 2:
          // Architectural micro-dash oriented along travel axis.
          canvas.rotate(angle);
          final rrect = RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: 9.0 * scale,
              height: 2.6 * scale,
            ),
            const Radius.circular(1.3),
          );
          canvas.drawRRect(rrect, paint);
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _GeometricSparkPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.origin != origin ||
      oldDelegate.palette != palette;
}

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:sirati/shared/widgets/ambient_motion.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Glides a single, subtle translucent specular sheen across [child] once on
/// mount and whenever [passKey] changes.
///
/// Designed for AI result arrival and Pro status confirmation moments:
/// - One-shot only (never loops infinitely).
/// - Zero colored glow shadows; paints a lightweight diagonal white specular
///   band clipped to [borderRadius] inside an isolated [RepaintBoundary].
/// - RTL/LTR-aware: sweeps from leading edge to trailing edge (right-to-left
///   in Arabic, left-to-right in English).
/// - Respects [MotionSettings.reduce] and [AmbientMotion.allowed] (including
///   the user's "Decorative motion" switch [AmbientMotion.enabled]).
class OneShotSpecularPass extends StatefulWidget {
  const OneShotSpecularPass({
    super.key,
    required this.child,
    this.passKey,
    this.sessionKey,
    this.borderRadius = BorderRadius.zero,
    this.duration = defaultDuration,
    this.sheenColor,
    this.maxOpacity,
    this.enabled = true,
  });

  final Widget child;

  /// When this value changes, a fresh one-shot specular pass plays.
  final Object? passKey;

  /// Optional session gate key. When non-null, the specular sheen plays at
  /// most once per app session for a given [sessionKey] (even across remounts
  /// or [passKey] updates).
  final String? sessionKey;

  /// Corner radius used to clip the specular sheen to match [child].
  final BorderRadiusGeometry borderRadius;

  /// Duration of a single sheen pass.
  final Duration duration;

  /// Specular highlight color (defaults to pure translucent white).
  final Color? sheenColor;

  /// Peak alpha of the sheen at mid-pass. Defaults to a subtle brightness-aware
  /// value (`0.26` in light mode, `0.14` in dark mode).
  final double? maxOpacity;

  /// Allows callers to disable triggering without removing the wrapper.
  final bool enabled;

  /// Default duration for a refined one-shot AI specular pass.
  static const defaultDuration = Duration(milliseconds: 650);

  /// Key on the active specular [CustomPaint] overlay, for tests.
  static const sheenKey = ValueKey('one-shot-specular-pass-sheen');

  static final Set<String> _playedSessionKeys = <String>{};

  /// Clears cached [sessionKey]s so widget tests start with a fresh session.
  @visibleForTesting
  static void resetSessionCacheForTesting() => _playedSessionKeys.clear();

  @override
  State<OneShotSpecularPass> createState() => OneShotSpecularPassState();
}

@visibleForTesting
class OneShotSpecularPassState extends State<OneShotSpecularPass>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  bool _didInitialPass = false;
  int _passCount = 0;

  /// Whether a specular pass is currently in flight, for tests.
  @visibleForTesting
  bool get isAnimating => _controller.isAnimating;

  /// Current normalized progress `0..1`, for tests.
  @visibleForTesting
  double get progress => _controller.value;

  /// Total number of specular passes triggered by this state, for tests.
  @visibleForTesting
  int get passCount => _passCount;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_onStatusChanged);
    AmbientMotion.enabled.addListener(_onMotionPreferenceChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_motionAllowed(context)) {
      _stopAndReset();
      return;
    }
    if (!_didInitialPass) {
      _didInitialPass = true;
      _triggerPass();
    }
  }

  @override
  void didUpdateWidget(OneShotSpecularPass oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (!widget.enabled) {
      _stopAndReset();
      return;
    }
    if (widget.passKey != oldWidget.passKey ||
        widget.sessionKey != oldWidget.sessionKey ||
        (!oldWidget.enabled && widget.enabled)) {
      _didInitialPass = true;
      _triggerPass();
    }
  }

  bool _motionAllowed(BuildContext context) {
    return !MotionSettings.reduce(context) && AmbientMotion.allowed(context);
  }

  void _onMotionPreferenceChanged() {
    if (!mounted) return;
    if (!_motionAllowed(context)) {
      _stopAndReset();
    }
  }

  void _onStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() {});
    }
  }

  void _triggerPass() {
    if (!mounted || !widget.enabled) return;
    if (!_motionAllowed(context)) return;
    final key = widget.sessionKey;
    if (key != null && !OneShotSpecularPass._playedSessionKeys.add(key)) {
      return;
    }
    _passCount++;
    _controller.forward(from: 0);
  }

  void _stopAndReset() {
    if (_controller.isAnimating || _controller.value != 0) {
      _controller
        ..stop()
        ..value = 0;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    AmbientMotion.enabled.removeListener(_onMotionPreferenceChanged);
    _controller
      ..removeStatusListener(_onStatusChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = widget.sheenColor ?? Colors.white; // ignore: hardcoded_color -- optical specular sheen highlight
    final maxOpacity = widget.maxOpacity ?? (isDark ? 0.14 : 0.26);

    return Stack(
      fit: StackFit.passthrough,
      children: [
        RepaintBoundary(child: widget.child),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final active =
                      _controller.isAnimating && _controller.value < 1.0;
                  if (!active) return const SizedBox.shrink();
                  return CustomPaint(
                    key: OneShotSpecularPass.sheenKey,
                    painter: OneShotSpecularPainter(
                      progress: _controller.value,
                      textDirection: direction,
                      borderRadius: widget.borderRadius,
                      color: color,
                      maxOpacity: maxOpacity,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Paints a single diagonal translucent specular band across its bounds.
@visibleForTesting
class OneShotSpecularPainter extends CustomPainter {
  const OneShotSpecularPainter({
    required this.progress,
    required this.textDirection,
    required this.borderRadius,
    required this.color,
    required this.maxOpacity,
  });

  final double progress;
  final TextDirection textDirection;
  final BorderRadiusGeometry borderRadius;
  final Color color;
  final double maxOpacity;

  /// Horizontal center of the specular band for a given surface [width],
  /// advancing from leading edge to trailing edge along [textDirection].
  @visibleForTesting
  double bandCenterX(double width) {
    final eased = MotionCurves.expoOut.transform(progress.clamp(0.0, 1.0));
    final bandWidth = _bandWidth(width);
    final span = width + bandWidth * 2;
    return textDirection == TextDirection.rtl
        ? (width + bandWidth) - span * eased
        : -bandWidth + span * eased;
  }

  static double _bandWidth(double width) => math.max(width * 0.42, 48.0);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || progress <= 0 || progress >= 1) return;

    final eased = MotionCurves.expoOut.transform(progress.clamp(0.0, 1.0));
    final envelope = math.sin(math.pi * eased);
    final peakAlpha = (maxOpacity * envelope).clamp(0.0, 1.0);
    if (peakAlpha <= 0.001) return;

    final rect = Offset.zero & size;
    final resolvedRadius = borderRadius.resolve(textDirection);

    canvas.save();
    if (resolvedRadius == BorderRadius.zero) {
      canvas.clipRect(rect);
    } else {
      canvas.clipRRect(resolvedRadius.toRRect(rect));
    }

    final bandWidth = _bandWidth(size.width);
    final centerX = bandCenterX(size.width);
    final halfW = bandWidth * 0.5;
    final tiltY = size.height * 0.22;
    final isRtl = textDirection == TextDirection.rtl;

    final from = Offset(isRtl ? centerX + halfW : centerX - halfW, 0);
    final to = Offset(isRtl ? centerX - halfW : centerX + halfW, tiltY);

    final paint = Paint()
      ..shader = ui.Gradient.linear(
        from,
        to,
        [
          color.withValues(alpha: 0),
          color.withValues(alpha: peakAlpha),
          color.withValues(alpha: 0),
        ],
        const [0.0, 0.5, 1.0],
      );

    canvas.drawRect(rect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(OneShotSpecularPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.textDirection != textDirection ||
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.color != color ||
      oldDelegate.maxOpacity != maxOpacity;
}

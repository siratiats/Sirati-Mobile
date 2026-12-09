import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/routing/edge_back_swipe.dart';
import 'package:sirati/core/routing/expand_page_route.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Carries source list scroll velocity and tap momentum into a pushed
/// destination route so incoming detail headers and heroes can settle smoothly
/// with inherited momentum.
class MotionVelocity extends InheritedWidget {
  const MotionVelocity({
    super.key,
    this.verticalVelocity = 0.0,
    this.tapVelocity = Offset.zero,
    required super.child,
  });

  /// Vertical scroll velocity (logical pixels/sec) at the moment of tap.
  /// Positive values indicate scrolling down the list.
  final double verticalVelocity;

  /// Tap/gesture momentum vector (logical pixels/sec), if captured.
  final Offset tapVelocity;

  /// Nearest inherited [MotionVelocity], or `null` when the route did not
  /// provide velocity handoff.
  static MotionVelocity? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MotionVelocity>();

  /// Inherited vertical scroll velocity, or `0.0` when absent.
  static double verticalOf(BuildContext context) =>
      maybeOf(context)?.verticalVelocity ?? 0.0;

  /// Clamped vertical momentum in `[-1.0, 1.0]`, returning `0.0` under
  /// [MotionSettings.reduce].
  static double normalizedVerticalOf(BuildContext context) {
    if (MotionSettings.reduce(context)) return 0.0;
    final velocity = verticalOf(context);
    return (velocity / 2400.0).clamp(-1.0, 1.0);
  }

  @override
  bool updateShouldNotify(MotionVelocity oldWidget) =>
      oldWidget.verticalVelocity != verticalVelocity ||
      oldWidget.tapVelocity != tapVelocity;
}

/// Settles an incoming detail header or hero vertically from inherited
/// [MotionVelocity] using [ContainerMorphRoute.routeSpring] physics.
///
/// Becomes a zero-overhead passthrough when velocity is negligible or when
/// [MotionSettings.reduce] is enabled.
class MotionVelocitySettle extends StatefulWidget {
  const MotionVelocitySettle({
    super.key,
    required this.child,
    this.velocity,
    this.maxOffset = 12.0,
    this.spring = ContainerMorphRoute.routeSpring,
  });

  final Widget child;
  final MotionVelocity? velocity;
  final double maxOffset;
  final SpringDescription spring;

  @override
  State<MotionVelocitySettle> createState() => _MotionVelocitySettleState();
}

class _MotionVelocitySettleState extends State<MotionVelocitySettle>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MotionSettings.reduce(context)) return;

    final inherited = widget.velocity ?? MotionVelocity.maybeOf(context);
    final rawVertical = inherited?.verticalVelocity ?? 0.0;
    final effectiveVelocity =
        rawVertical.abs() >= 1.0 ? rawVertical : (inherited?.tapVelocity.dy ?? 0.0);
    if (effectiveVelocity.abs() < 1.0) return;

    final normalized = widget.velocity == null
        ? (rawVertical.abs() >= 1.0
            ? MotionVelocity.normalizedVerticalOf(context)
            : (effectiveVelocity / 2400.0).clamp(-1.0, 1.0))
        : (effectiveVelocity / 2400.0).clamp(-1.0, 1.0);
    final initialOffset = normalized * widget.maxOffset;
    if (initialOffset.abs() < 0.25) return;

    final controller = AnimationController.unbounded(
      vsync: this,
      value: initialOffset,
    );
    _controller = controller;
    controller.animateWith(
      SpringSimulation(
        widget.spring,
        initialOffset,
        0.0,
        0.0,
        tolerance: const Tolerance(distance: 0.05, velocity: 0.5),
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null || MotionSettings.reduce(context)) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: controller,
      child: widget.child,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, controller.value),
        child: child,
      ),
    );
  }
}

/// Captures recent vertical scroll velocity from [ScrollNotification]s so
/// card taps can hand scroll momentum into [ContainerMorphRoute].
class ScrollVelocityTracker {
  static const _decayWindow = Duration(milliseconds: 250);
  static const _maxVelocity = 6000.0;

  double _velocity = 0.0;
  Duration? _lastTimestamp;
  Timer? _decayTimer;

  /// Recent vertical velocity in logical pixels/sec, decaying to `0.0` once
  /// the list has been idle beyond [_decayWindow].
  double get currentVelocity => _velocity;

  /// Feeds a [ScrollNotification] without blocking notification bubbling.
  bool onNotification(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0.0;
      if (delta.abs() >= 0.5) {
        final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
        final previous = _lastTimestamp;
        if (previous != null) {
          final dtMs = (now - previous).inMilliseconds;
          if (dtMs > 0 && dtMs <= 120) {
            _velocity = (delta / (dtMs / 1000.0)).clamp(
              -_maxVelocity,
              _maxVelocity,
            );
          }
        }
        _lastTimestamp = now;
        _decayTimer?.cancel();
        _decayTimer = Timer(_decayWindow, reset);
      }
    }
    return false;
  }

  void reset() {
    _decayTimer?.cancel();
    _decayTimer = null;
    _velocity = 0.0;
    _lastTimestamp = null;
  }

  void dispose() => reset();
}

/// Route arguments extending [ExpandFrom] with card surface fill and scroll
/// velocity handoff for [AppRouter].
@immutable
class ContainerMorphFrom extends ExpandFrom {
  const ContainerMorphFrom(
    super.origin, {
    super.arguments,
    this.surfaceColor,
    this.destinationColor,
    this.verticalVelocity = 0.0,
    this.tapVelocity = Offset.zero,
  });

  final Color? surfaceColor;
  final Color? destinationColor;
  final double verticalVelocity;
  final Offset tapVelocity;
}

/// Liquid container morph route driven by interruptible spring physics.
///
/// Extends [ExpandPageRoute] so existing route observers and contracts stay
/// compatible, while upgrading the transition to:
/// - Drive forward/reverse/cancel motion with [SpringSimulation] matching
///   `MotionSprings.route` (`mass: 1.0, stiffness: 380.0, damping: 34.0`).
/// - Morph surface fill color (`surfaceColor` -> destination scaffold fill),
///   continuous rounded corner radius (`origin.radius` -> `0`), and container
///   bounds with zero extra `BackdropFilter` layers.
/// - Deliver [MotionVelocity] to descendants of the pushed destination.
/// - Fall back to a crisp crossfade (no zoom or rect morph) under
///   [MotionSettings.reduce].
/// - Preserve full LTR & RTL [EdgeBackSwipe] shrink-back onto the source card.
class ContainerMorphRoute<T> extends ExpandPageRoute<T> {
  ContainerMorphRoute({
    required super.origin,
    required super.builder,
    super.settings,
    this.surfaceColor,
    this.destinationColor,
    this.verticalVelocity = 0.0,
    this.tapVelocity = Offset.zero,
    this.spring = routeSpring,
  });

  /// Interruptible spring matching `MotionSprings.route`.
  static const SpringDescription routeSpring = SpringDescription(
    mass: 1.0,
    stiffness: 380.0,
    damping: 34.0,
  );

  /// Key on the morphing background surface layer, for widget tests.
  static const surfaceKey = ValueKey('container-morph-surface');

  final Color? surfaceColor;
  final Color? destinationColor;
  final double verticalVelocity;
  final Offset tapVelocity;
  final SpringDescription spring;

  CurvedAnimation? _contentOpacity;

  bool get _reduceFromNavigator {
    final navContext = navigator?.context;
    return navContext != null && MotionSettings.reduce(navContext);
  }

  @override
  Duration get transitionDuration =>
      _reduceFromNavigator ? MotionDurations.fast : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration => _reduceFromNavigator
      ? MotionDurations.fast
      : super.reverseTransitionDuration;

  @override
  Simulation? createSimulation({required bool forward}) {
    if (_reduceFromNavigator) return null;
    final c = controller;
    final start = c?.value ?? (forward ? 0.0 : 1.0);
    final end = forward ? 1.0 : 0.0;
    final velocity = c?.velocity ?? 0.0;
    return SpringSimulation(
      spring,
      start,
      end,
      velocity,
      tolerance: const Tolerance(distance: 1e-3, velocity: 1e-3),
    );
  }

  @override
  void handleCancelBackGesture() {
    final c = controller;
    if (!_reduceFromNavigator && isCurrent && c != null && !c.isCompleted) {
      final simulation = createSimulation(forward: true);
      if (simulation != null) {
        c.animateWith(simulation);
        late final AnimationStatusListener done;
        done = (status) {
          if (status.isAnimating) return;
          c.removeStatusListener(done);
          navigator?.didStopUserGesture();
        };
        c.addStatusListener(done);
        return;
      }
    }
    super.handleCancelBackGesture();
  }

  @override
  void dispose() {
    _contentOpacity?.dispose();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final page = super.buildPage(context, animation, secondaryAnimation);
    return MotionVelocity(
      verticalVelocity: verticalVelocity,
      tapVelocity: tapVelocity,
      child: page,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MotionSettings.reduce(context)) {
      return EdgeBackSwipe(
        route: this,
        child: FadeTransition(
          opacity: animation,
          child: child,
        ),
      );
    }

    final c = context.sirati;
    final startColor = surfaceColor ?? c.cardFill;
    final endColor =
        destinationColor ?? Theme.of(context).scaffoldBackgroundColor;
    final shadowColor = Theme.of(context).colorScheme.shadow;

    final contentOpacity = _contentOpacity ??= CurvedAnimation(
      parent: animation,
      curve: const Interval(0.0, 0.52, curve: Curves.easeOut),
    );

    final clipper = _MorphRevealClipper(origin: origin, progress: animation);
    final size = MediaQuery.sizeOf(context);
    final focus = Alignment(
      size.width == 0 ? 0 : origin.rect.center.dx / size.width * 2 - 1,
      size.height == 0 ? 0 : origin.rect.center.dy / size.height * 2 - 1,
    );

    final reveal = AnimatedBuilder(
      animation: animation,
      builder: (context, page) {
        final t = animation.isCompleted
            ? 1.0
            : animation.isDismissed
                ? 0.0
                : animation.value.clamp(0.0, 1.0);
        final moving = !animation.isCompleted && !animation.isDismissed;
        final morphedSurface = Color.lerp(startColor, endColor, t) ?? endColor;
        final zoom = ExpandPageRoute.zoomFrom +
            (1 - ExpandPageRoute.zoomFrom) *
                math.min(1.0, t / ExpandPageRoute.zoomEndsAt);

        return CustomPaint(
          painter: moving
              ? _MorphShadowPainter(
                  clipper: clipper,
                  color: shadowColor,
                  lift: math.sin(math.pi * t),
                )
              : null,
          child: ClipRRect(
            key: ExpandPageRoute.revealKey,
            clipBehavior: moving ? Clip.antiAlias : Clip.none,
            clipper: clipper,
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                Positioned.fill(
                  child: ColoredBox(
                    key: surfaceKey,
                    color: morphedSurface,
                  ),
                ),
                Transform.scale(
                  key: ExpandPageRoute.zoomKey,
                  scale: zoom,
                  alignment: focus,
                  child: page,
                ),
              ],
            ),
          ),
        );
      },
      child: FadeTransition(
        opacity: contentOpacity,
        child: RepaintBoundary(child: child),
      ),
    );
    return EdgeBackSwipe(route: this, child: reveal);
  }
}

class _MorphRevealClipper extends CustomClipper<RRect> {
  _MorphRevealClipper({required this.origin, required this.progress})
      : super(reclip: progress);

  final ExpandOrigin origin;
  final Animation<double> progress;

  @override
  RRect getClip(Size size) {
    final t = progress.isCompleted
        ? 1.0
        : progress.isDismissed
            ? 0.0
            : progress.value.clamp(0.0, 1.0);
    final screen = Offset.zero & size;
    final from = origin.rect.overlaps(screen)
        ? origin.rect.intersect(screen)
        : origin.rect;
    final rect = Rect.lerp(from, screen, t)!;
    return RRect.fromRectAndRadius(
      rect,
      Radius.circular(origin.radius * (1.0 - t)),
    );
  }

  @override
  bool shouldReclip(_MorphRevealClipper oldClipper) =>
      oldClipper.origin != origin || oldClipper.progress != progress;
}

class _MorphShadowPainter extends CustomPainter {
  _MorphShadowPainter({
    required this.clipper,
    required this.color,
    required this.lift,
  });

  final _MorphRevealClipper clipper;
  final Color color;
  final double lift;

  @override
  void paint(Canvas canvas, Size size) {
    if (lift <= 0) return;
    final path = Path()..addRRect(clipper.getClip(size));
    canvas.drawShadow(path, color.withValues(alpha: 0.45), 24 * lift, false);
  }

  @override
  bool shouldRepaint(_MorphShadowPainter old) =>
      old.lift != lift || old.color != color;
}

/// Registers [ContainerMorphRoute] with [AppRouter] for [ContainerMorphFrom]
/// transitions without coupling `core/` or `shared/` to feature routes.
void registerContainerMorphRouteBuilder() {
  AppRouter.registerExpandRouteBuilder((child, settings, expandFrom) {
    if (expandFrom is ContainerMorphFrom) {
      return ContainerMorphRoute<dynamic>(
        origin: expandFrom.origin,
        surfaceColor: expandFrom.surfaceColor,
        destinationColor: expandFrom.destinationColor,
        verticalVelocity: expandFrom.verticalVelocity,
        tapVelocity: expandFrom.tapVelocity,
        settings: settings,
        builder: (_) => child,
      );
    }
    return null;
  });
}

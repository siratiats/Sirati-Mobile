import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter/widgets.dart';

/// The back swipe of every page in the app: a drag that starts on the
/// reading start edge (the right in Arabic, the left in English) pulls the
/// page off with the finger. Let go past half way, or flick toward the end
/// edge, and the page goes back; otherwise it settles in again (cancelled).
///
/// It drives the route's own animation through the public back-gesture hooks
/// of [TransitionRoute], so the same swipe works whatever the route draws:
/// the standard slide, a card shrinking back, or a fade. A screen that blocks
/// going back ([PopScope] with `canPop: false`, an open form) refuses it,
/// because [ModalRoute.popGestureEnabled] says so.
class EdgeBackSwipe extends StatefulWidget {
  const EdgeBackSwipe({
    super.key,
    required this.route,
    required this.child,
    this.spring = EdgeBackSwipe.springRoute,
  });

  final PageRoute<dynamic> route;
  final Widget child;
  final SpringDescription spring;

  /// Route spring constants kept equal to `MotionSprings.route` (core cannot
  /// import shared; `rtl_page_transitions_test.dart` holds the two together).
  static const springRoute = SpringDescription(
    mass: 1.0,
    stiffness: 380.0,
    damping: 34.0,
  );

  /// Width of the strip along the start edge where a swipe can begin.
  static const edgeWidth = 20.0;

  /// A flick at least this fast (screen widths per second) decides the
  /// outcome on its own, whichever side of half way the page is.
  static const minFlingVelocity = 1.0;

  @override
  State<EdgeBackSwipe> createState() => _EdgeBackSwipeState();
}

enum _SpringTarget { cancel, commit }

class _EdgeBackSwipeState extends State<EdgeBackSwipe>
    with SingleTickerProviderStateMixin {
  late final HorizontalDragGestureRecognizer _recognizer =
      HorizontalDragGestureRecognizer(debugOwner: this)
        ..onStart = _start
        ..onUpdate = _update
        ..onEnd = _end
        ..onCancel = _cancel;

  AnimationController? _springController;

  AnimationController _ensureSpringController() =>
      _springController ??= AnimationController.unbounded(vsync: this)
        ..addListener(_onSpringTick);

  /// How much of the page is still on screen during a swipe, 1 → 0; null
  /// when no swipe is running.
  double? _shown;
  NavigatorState? _navigator;
  bool _inUserGesture = false;
  _SpringTarget? _springTarget;

  PageRoute<dynamic> get _route => widget.route;

  /// Turns a drag toward the end edge into a positive number.
  double _logical(double dx) =>
      Directionality.of(context) == TextDirection.rtl ? -dx : dx;

  void _onSpringTick() {
    final controller = _springController;
    if (!mounted || controller == null || _springTarget == null || !_route.isCurrent) {
      return;
    }
    _route.handleUpdateBackGestureProgress(
      progress: controller.value.clamp(0.0, 1.0),
    );
  }

  void _pointerDown(PointerDownEvent event) {
    final canInterruptSpring = _springTarget == _SpringTarget.cancel &&
        _route.isCurrent &&
        !_route.isFirst &&
        !_route.willHandlePopInternally &&
        _route.popDisposition != RoutePopDisposition.doNotPop;
    if (_route.popGestureEnabled || canInterruptSpring) {
      _recognizer.addPointer(event);
    }
  }

  void _start(DragStartDetails _) {
    if (!_route.isCurrent) return;
    _navigator = _route.navigator;
    final springController = _springController;
    if (springController != null && springController.isAnimating) {
      _springTarget = null;
      springController.stop();
      _shown = (_route.animation?.value ?? 1.0).clamp(0.0, 1.0);
      if (!_inUserGesture) {
        _inUserGesture = true;
        _route.handleStartBackGesture(progress: _shown!);
      } else {
        _route.handleUpdateBackGestureProgress(progress: _shown!);
      }
      return;
    }
    _shown = 1;
    _inUserGesture = true;
    _route.handleStartBackGesture(progress: 1);
  }

  void _update(DragUpdateDetails details) {
    final shown = _shown;
    if (shown == null) return;
    final width = context.size?.width ?? 0;
    if (width <= 0) return;
    _shown = (shown - _logical(details.primaryDelta!) / width).clamp(0.0, 1.0);
    _route.handleUpdateBackGestureProgress(progress: _shown!);
  }

  void _end(DragEndDetails details) {
    final width = context.size?.width ?? 0;
    final velocity = width <= 0
        ? 0.0
        : _logical(details.velocity.pixelsPerSecond.dx) / width;
    _finish(velocity);
  }

  void _cancel() => _finish(0);

  void _finish(double velocity) {
    final shown = _shown;
    final navigator = _navigator;
    _shown = null;
    if (shown == null || navigator == null) return;
    final goBack = velocity.abs() >= EdgeBackSwipe.minFlingVelocity
        ? velocity > 0
        : shown < .5;
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (!goBack || !_route.isCurrent) {
      if (reduce || !_route.isCurrent) {
        _navigator = null;
        _inUserGesture = false;
        _route.handleUpdateBackGestureProgress(progress: 1.0);
        _route.handleCancelBackGesture();
        return;
      }
      _springTarget = _SpringTarget.cancel;
      final simulation = SpringSimulation(
        widget.spring,
        shown,
        1.0,
        -velocity,
      );
      _ensureSpringController()
          .animateWith(simulation)
          .whenCompleteOrCancel(() {
        if (!mounted || _springTarget != _SpringTarget.cancel) return;
        _springTarget = null;
        _navigator = null;
        _inUserGesture = false;
        if (_route.isCurrent) {
          _route.handleUpdateBackGestureProgress(progress: 1.0);
          _route.handleCancelBackGesture();
        } else if (navigator.mounted && navigator.userGestureInProgress) {
          navigator.didStopUserGesture();
        }
      });
      return;
    }

    if (reduce) {
      _navigator = null;
      _inUserGesture = false;
      _route.handleUpdateBackGestureProgress(progress: 0.0);
      navigator.pop();
      if (navigator.mounted && navigator.userGestureInProgress) {
        navigator.didStopUserGesture();
      }
      return;
    }

    _springTarget = _SpringTarget.commit;
    final simulation = SpringSimulation(
      widget.spring,
      shown,
      0.0,
      -velocity,
    );
    _ensureSpringController()
        .animateWith(simulation)
        .whenCompleteOrCancel(() {
      if (!mounted || _springTarget != _SpringTarget.commit) return;
      _springTarget = null;
      _navigator = null;
      _inUserGesture = false;
      if (_route.isCurrent) {
        _route.handleUpdateBackGestureProgress(progress: 0.0);
        navigator.pop();
      }
      if (navigator.mounted && navigator.userGestureInProgress) {
        navigator.didStopUserGesture();
      }
    });
  }

  @override
  void dispose() {
    _springTarget = null;
    _springController?.dispose();
    _recognizer.dispose();
    // Disposed mid-swipe: never leave the navigator thinking a finger is down.
    final navigator = _navigator;
    if (_inUserGesture && navigator != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted && navigator.userGestureInProgress) {
          navigator.didStopUserGesture();
        }
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A notch on the start side widens the strip to clear it.
    final padding = MediaQuery.paddingOf(context);
    final notch = Directionality.of(context) == TextDirection.rtl
        ? padding.right
        : padding.left;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width:
              notch > EdgeBackSwipe.edgeWidth ? notch : EdgeBackSwipe.edgeWidth,
          child: Listener(
            onPointerDown: _pointerDown,
            behavior: HitTestBehavior.translucent,
          ),
        ),
      ],
    );
  }
}
